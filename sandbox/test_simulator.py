"""Checks for physics and image formation independent of the tracking code."""
import json
from math import cos, hypot, radians, sin, tan
import unittest

import numpy as np

from sandbox.simulator import (
    GRAVITY, RADIUS, SCENES, Flight, generate, position, project, trajectory,
)


class FlightTests(unittest.TestCase):
    def test_vacuum_matches_closed_form(self):
        for heading in (0, 7, -7):
            shot = Flight(55, 17, heading, 0, 0, 0, 0)
            flight = trajectory(shot, air=0)
            t = 2 * shot.speed * sin(radians(shot.angle)) / GRAVITY
            distance = t * shot.speed * cos(radians(shot.angle))
            self.assertAlmostEqual(flight[0][-1], t, delta=2e-6)
            x, y, z = flight[1][-1]
            self.assertEqual(y, RADIUS)
            self.assertAlmostEqual(x, distance*sin(radians(heading)), delta=.001)
            self.assertAlmostEqual(z, distance*cos(radians(heading)), delta=.001)
            self.assertGreater(position(flight, t/2)[1], RADIUS)
            self.assertEqual(position(flight, -1), (0, RADIUS, 0))
            self.assertEqual(position(flight, t+1), (x, y, z))

    def test_axis_and_alternate_aerodynamics(self):
        def landing(axis, variant=False):
            shot = Flight(50, 15, 0, 2500, axis, 0, 0, variant)
            return trajectory(shot)[1][-1]
        self.assertEqual(landing(0)[0], 0)
        self.assertGreater(landing(10)[0], 0)
        self.assertAlmostEqual(landing(10)[0], -landing(-10)[0])
        self.assertNotAlmostEqual(landing(0)[2], landing(0, True)[2])

    def test_near_identical_centres_different_speeds(self):
        # When camera scale is uncertain, even an excellent 2-D fit does not
        # imply an accurate speed. Hold both launch times and frame rate fixed.
        def trace(scale, angle):
            cam = dict(f=1440, cx=540, cy=960, pitch=5, offset_x=0,
                       height=RADIUS+(1.025-RADIUS)*scale, distance=2.75*scale)
            shot = Flight(50*scale, angle, 2, 3000, 0, 0, 0)
            flight = trajectory(shot)
            return [project(position(flight, i/120), cam) for i in range(28)]

        slow = trace(1, 16)
        fast = trace(1.15, 15.8)
        errors = [hypot(a[0]-b[0], a[1]-b[1]) for a, b in zip(slow, fast)]
        self.assertLess(max(errors), 2.3)
        self.assertNotEqual(slow[0][2], fast[0][2])  # size provides a scale cue

    def test_camera_reference_points(self):
        cam = dict(f=800, cx=270, cy=480, height=1, distance=4,
                   offset_x=0, pitch=0)
        x, y, r = project((.2, 0, 0), cam)
        self.assertEqual((x, y), (310, 680))
        self.assertAlmostEqual(r, RADIUS * 200)
        self.assertAlmostEqual(project((.2, 0, 4), cam)[2], r/2)
        cam['pitch'] = 5
        self.assertAlmostEqual(project((0, 1, 0), cam)[1],
                               480 - 800*tan(radians(5)))


class FixtureTests(unittest.TestCase):
    def test_repeatability_and_separate_truth(self):
        frames, truth = generate(321, 'clutter', width=360)
        replay, again = generate(321, 'clutter', width=360)
        self.assertEqual(truth, again)
        # Mutating labels must not burn in or move a ball on replay.
        truth['frames'][0]['x'] = -2000
        for a, b in zip(frames, replay, strict=True):
            np.testing.assert_array_equal(a, b)
            self.assertEqual(a.shape, (640, 360))
            self.assertEqual(a.dtype, np.uint8)

    def test_all_scene_contracts(self):
        for scene in SCENES:
            with self.subTest(scene=scene):
                frames, truth = generate(824, scene)
                json.dumps(truth, allow_nan=False)
                rows = truth['frames']
                self.assertEqual([r['t'] for r in rows], [i/60 for i in range(54)])
                self.assertTrue(.60 < rows[0]['y']/960 < .86)
                self.assertTrue(.42 < rows[0]['x']/540 < .58)
                self.assertEqual(sum(1 for _ in frames), len(rows))
                if scene == 'empty':
                    self.assertIsNone(truth['impact'])
                    self.assertIsNone(truth['carry'])
                    self.assertFalse(any(r['visible'] for r in rows))
                    self.assertTrue(all(r['xyz'] == rows[0]['xyz'] for r in rows))
                else:
                    self.assertTrue(any(r['visible'] for r in rows))
                    self.assertGreaterEqual(rows[-1]['t']-truth['impact'], .5)
                    self.assertFalse(any(r['visible'] for r in rows
                                         if r['t'] < truth['impact']))
                    x, y, z = truth['landing']
                    self.assertAlmostEqual(truth['carry']*.9144, hypot(x, z))
                    self.assertEqual(y, RADIUS)

    def test_rendered_centroid_and_timestamps(self):
        # Measure directly in the rendered image without invoking the detector.
        frames, truth = generate(113, 'straight', width=1080, fps=120, color=True)
        for i, frame in enumerate(frames):
            label = truth['frames'][i]
            self.assertEqual(frame.shape, (1920, 1080, 3))
            self.assertEqual(label['t'], i/120)
            if i == 0 or i == 54:
                x, y = round(label['x']), round(label['y'])
                tile = frame[y-15:y+16, x-15:x+16].min(axis=2)
                yy, xx = np.where(tile > 205)
                self.assertTrue(len(xx))
                self.assertAlmostEqual(xx.mean()+x-15, label['x'], delta=.7)
                self.assertAlmostEqual(yy.mean()+y-15, label['y'], delta=.7)

    def test_occlusion_actually_obscures_pixels(self):
        # Regression for fast shots crossing a thin beam between exposures.
        for seed in (5, 58, 72, 119, 152, 153, 272, 292):
            frames, truth = generate(seed, 'occlusion')
            rows = truth['frames']
            visible = [i for i, row in enumerate(rows) if row['visible']]
            hidden = [i for i in range(min(visible), max(visible)) if not rows[i]['visible']]
            self.assertTrue(hidden, seed)
            blocked = []
            for i, frame in enumerate(frames):
                if i in hidden:
                    x, y = round(rows[i]['x']), round(rows[i]['y'])
                    blocked.append(frame[y, x] < 100)
            self.assertTrue(any(blocked), seed)


if __name__ == '__main__':
    unittest.main()
