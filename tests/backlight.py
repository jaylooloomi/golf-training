"""Paired stress test. Run from the repository root after make batch."""
from concurrent.futures import ProcessPoolExecutor
import json
from pathlib import Path
import sys
from tempfile import TemporaryDirectory

import cv2
import numpy as np

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))

from evaluation.encode import encode
from evaluation.predict import predict
from evaluation.run import SUITES, digest, save
from evaluation.score import score
from sandbox.simulator import generate


# Each field is fixed across frames and scenes. After evaluating the three
# central conditions, test the same strong source near either edge.
FIELDS = {
    'control':  (0., .5),
    'moderate': (.50, .5),
    'strong':   (.88, .5),
    'left':     (.88, .05),
    'right':    (.88, .95),
}
COUNT = 50


def backlit(frames, width, peak, center_x):
    """A synthetic veiling-glare field in image space, not calibrated lux."""
    if peak == 0:
        yield from frames
        return
    height = width * 16 // 9
    y, x = np.ogrid[:height, :width]
    r2 = ((x - width * center_x)**2 + (y - height * .35)**2) / (.28 * width)**2
    veil = (peak * (.2 + .8 * np.exp(-.5 * r2))).astype(np.float32)
    gain, glow = 1 - veil, 255 * veil
    for frame in frames:
        yield np.rint(frame * gain + glow).astype(np.uint8)


def run_case(row, conditions=FIELDS):
    cv2.setNumThreads(1)
    w, fps = row['width'], row['fps']
    results = {}
    with TemporaryDirectory(dir=ROOT / 'runs') as tmp:
        film = Path(tmp) / 'input.mp4'
        for name in conditions:
            level, center_x = FIELDS[name]
            frames, truth = generate(row['seed'], row['scene'], w, fps, variant=row['variant'])
            encode(film, backlit(frames, w, level, center_x), w, fps)
            video_hash = digest(film)
            if level == 0 and video_hash != row['video_sha256']:
                raise ValueError(f"Control film mismatch at seed {row['seed']}")
            prediction = predict(film)
            metrics = score(truth, prediction, w)
            if level == 0 and any(row[key] != metrics[key] for key in ('passed','correct','visible','tp','fp','fn')):
                raise ValueError(f"Control tracking mismatch at seed {row['seed']}")
            results[name] = dict(video_sha256=video_hash, **metrics)
    return dict(seed=row['seed'], scene=row['scene'], night=row['night'], results=results)


def summarize(cases, level):
    shots = [case['results'][level] for case in cases if case['scene'] != 'empty']
    empty = [case['results'][level] for case in cases if case['scene'] == 'empty']
    rows = shots + empty
    tp, fp = (sum(r[key] for r in rows) for key in ('tp', 'fp'))
    return dict(n=len(rows), passed=sum(r['passed'] for r in rows),
                shots=len(shots), empty=len(empty), tp=tp, fp=fp, fn=len(shots)-tp,
                precision=tp/(tp+fp) if tp+fp else None, recall=tp/len(shots),
                false_positives_on_empty=sum(not r['passed'] for r in empty),
                coverage=sum(r['coverage'] or 0 for r in shots)/len(shots),
                visible=sum(r['visible'] for r in shots),
                correct=sum(r['correct'] for r in shots), missed=sum(r['missed'] for r in shots))


def main():
    start, _ = SUITES['validation']
    reference = ROOT / 'runs' / f'validation-{start}' / 'report.json'
    baseline = json.loads(reference.read_text())
    rows = baseline['cases']
    if baseline['suite'] != 'validation' or [r['seed'] for r in rows] != list(range(start, start+200)):
        raise ValueError('Expected the full validation set in original order')
    if any(digest(ROOT / src) != sha for src, sha in baseline['sources'].items()):
        raise ValueError('Regenerate validation after changes to sandbox or tracker')
    with ProcessPoolExecutor(3) as pool:
        cases = list(pool.map(run_case, rows[:COUNT]))
        # Additional paired shots are reported separately from the fixed 50.
        extra = list(pool.map(run_case, rows[COUNT:], [('strong',)] * (len(rows) - COUNT)))
    manifest = json.loads((ROOT / 'tests/fixtures/replay-hashes.json').read_text())
    if {str(c['seed']): c['results']['strong']['video_sha256'] for c in cases} != manifest['strong']:
        raise ValueError('Strong backlight films changed from the original 50')
    totals = {name: summarize(cases, name) for name in FIELDS}
    extra_total = summarize(extra, 'strong')
    fields = {k: dict(peak=p, center_x=x) for k, (p, x) in FIELDS.items()}
    print(json.dumps(dict(groups=totals, additional_strong=extra_total), indent=2))
    if any(group['passed'] != COUNT for group in totals.values()) or extra_total['passed'] != len(extra):
        failures = [(c['seed'], name) for c in cases+extra for name, r in c['results'].items()
                    if not r['passed']]
        raise SystemExit(f'Backlight regression: {failures}')
    save(ROOT / 'reports/backlight.json', dict(fields=fields, groups=totals, cases=cases,
        additional_strong=dict(summary=extra_total, cases=extra)))


if __name__ == '__main__':
    main()
