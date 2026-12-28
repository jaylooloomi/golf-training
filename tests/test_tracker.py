import copy
import ctypes as c
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

import cv2
import numpy as np

from backlight import backlit, FIELDS
from evaluation.encode import encode
from evaluation.estimate import estimate
from evaluation.predict import core, predict
from evaluation.score import score
from sandbox.simulator import generate


class VideoTests(unittest.TestCase):
    def setUp(self):
        self.folder = tempfile.TemporaryDirectory()
        self.addCleanup(self.folder.cleanup)
        self.movie = Path(self.folder.name)/'input.mp4'

    def test_reference_club_regression(self):
        for seed, scene in [(10018,'straight'), (10190,'right'), (10395,'left')]:
            with self.subTest(seed=seed):
                frames, truth = generate(seed, scene)
                encode(self.movie, frames, 540, 60)
                self.assertTrue(score(truth, predict(self.movie), 540)['passed'])

    def test_small_white_ball_in_direct_glare(self):
        for seed, scene in [(20000, 'straight'), (20028, 'occlusion'),
                            (20048, 'clutter'), (20049, 'empty')]:
            with self.subTest(seed=seed):
                frames, truth = generate(seed, scene, variant=seed >= 20025)
                encode(self.movie, backlit(frames, 540, *FIELDS['strong']), 540, 60)
                self.assertTrue(score(truth, predict(self.movie), 540)['passed'])

    def test_glare_does_not_extend_a_missing_ball(self):
        # A whiteout after a visible launch has no ball evidence, even if the
        # expected flight path could still be calculated from the previous frames.
        frames, _ = generate(20000, 'straight')
        def whiteout():
            for i, frame in enumerate(backlit(frames, 540, *FIELDS['strong'])):
                yield frame if i < 27 else np.full_like(frame, 255)
        encode(self.movie, whiteout(), 540, 60)
        result = predict(self.movie)
        self.assertEqual(len(result['hits']), 1)
        self.assertTrue(all(frame['x'] is None for frame in result['frames'][27:]))

    def test_no_answer_file_needed(self):
        frames, truth = generate(72, 'clutter')
        encode(self.movie, frames, 540, 60)
        result = predict(self.movie)
        # Independent process sees only an opaque movie path.
        renamed = self.movie.with_name('foo.mp4')
        self.movie.rename(renamed)
        truth['impact'] = None
        (renamed.parent/'truth.json').write_text(json.dumps(truth))
        repeat = subprocess.check_output([sys.executable,'-m','evaluation.predict',str(renamed)])
        self.assertEqual(result, json.loads(repeat))
        self.assertEqual(len(result['hits']),1)

    def test_negative_and_unmeasurable_cases(self):
        frames, truth = generate(37, 'empty')
        encode(self.movie, frames, 540, 60)
        result = predict(self.movie)
        self.assertTrue(score(truth, result, 540)['passed'])
        self.assertIsNone(estimate(result, {}))
        self.assertIsNone(estimate(dict(hits=[.3], impact=.3, frames=[]), {}))
        result['hits'] = [.3]
        self.assertFalse(score(truth, result, 540)['passed'])

    def test_extra_high_rate_and_dropped_frames(self):
        frames, truth = generate(306, 'left', fps=240)
        tracker = core.gt_create(540,960)
        self.addCleanup(core.gt_destroy,tracker)
        x, y = c.c_float(), c.c_float()
        saved, prediction = [], dict(frames=[], hits=[])
        # Padded camera rows, variable sample spacing, no interpolation.
        for i,(frame, ref) in enumerate(zip(frames,truth['frames'],strict=True)):
            if i % 7 == 4:
                continue
            image = np.pad(frame,((0,0),(0,36)))
            code = core.gt_step(tracker,image.ctypes.data,image.strides[0],ref['t'],x,y)
            if code == 2:
                prediction['hits'].append(ref['t'])
            prediction['frames'].append(dict(t=ref['t'],x=x.value if code else None,
                                               y=y.value if code else None))
            saved.append(ref)
        truth['frames'] = saved
        self.assertTrue(score(truth,prediction,540)['passed'])

    def test_reject_invalid_camera_state(self):
        self.assertIsNone(core.gt_create(-1, 720))
        self.assertIsNone(core.gt_create(10000, 720))
        self.assertIsNone(core.gt_create(1920,1080))
        engine = core.gt_create(540,960)
        self.addCleanup(core.gt_destroy,engine)
        frame = np.zeros((960,540), dtype=np.uint8)
        x, y = c.c_float(), c.c_float()
        for stride, t in [(540,0),(540,0),(500,1),(540,float('nan'))]:
            self.assertEqual(core.gt_step(engine,frame.ctypes.data,stride,t,x,y),0)

    def test_two_consecutive_swings(self):
        def shots():
            for _ in range(2):
                frames,_ = generate(4,'straight')
                tee = next(frames)
                for _ in range(75):
                    yield tee
                yield from frames
        encode(self.movie, shots(), 540, 60)
        self.assertEqual(len(predict(self.movie)['hits']),2)


class EvaluatorTests(unittest.TestCase):
    def test_gate_cannot_pass_on_missing_frames_or_duplicates(self):
        ref = dict(impact=0, frames=[dict(t=i/60, visible=True, x=100, y=120) for i in range(10)])
        p = dict(hits=[.03], frames=copy.deepcopy(ref['frames']))
        self.assertTrue(score(ref,p,540)['passed'])
        p['hits'].append(.04)
        self.assertFalse(score(ref,p,540)['passed'])
        p['hits'] = [.101]
        self.assertFalse(score(ref,p,540)['passed'])
        p['hits'] = [.02]
        p['frames'][0]['x'] = None
        self.assertTrue(score(ref,p,540)['passed'])
        p['frames'][1]['x'] += 3  # 6 pixels after normalization
        self.assertFalse(score(ref,p,540)['passed'])
        p['frames'].pop()
        with self.assertRaises(ValueError):
            score(ref,p,540)


if __name__ == '__main__':
    cv2.setNumThreads(1)
    unittest.main()
