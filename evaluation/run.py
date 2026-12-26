"""Reproducible H.264 end-to-end evaluation, starting at the video interface."""
import argparse
from concurrent.futures import ProcessPoolExecutor
from hashlib import sha256
import json
from pathlib import Path
import shutil
import sys

import cv2
import numpy as np

from sandbox.simulator import generate, SCENES
from .encode import encode
from .predict import predict
from .estimate import estimate
from .score import score

ROOT = Path(__file__).resolve().parents[1]
# Every fifth slot is empty. Each other scene occurs equally often.
MIX = (*SCENES[:4], 'empty', SCENES[4], *SCENES[:3], 'empty',
       SCENES[3], SCENES[4], *SCENES[:2], 'empty', *SCENES[2:5], 'straight', 'empty',
       *SCENES[1:5], 'empty')
SUITES = {'smoke': (0, 20), 'demo': (1200, 6), 'dev': (10000, 600),
          'validation': (20000, 200), 'holdout': (30000, 200), 'final': (40000, 30)}


def save(filename, obj):
    filename.write_text(json.dumps(obj, allow_nan=False, ensure_ascii=False, indent=2)+'\n')


def digest(file):
    return sha256(file.read_bytes()).hexdigest()


def one(args):
    suite, directory, i, seed = args
    cv2.setNumThreads(1)
    hd = suite in ('final', 'demo')
    scene = SCENES[i % 6] if hd or suite == 'smoke' else MIX[i % len(MIX)]
    w, fps = (1080, 120) if hd else (540, 60)
    variant = (i // 6) % 2 == 1 if hd else (i//25) % 2 == 1
    path = directory / f'{i+1:04d}'
    path.mkdir(exist_ok=True, parents=True)
    frames, labels = generate(seed, scene, w, fps, variant=variant, color=hd)
    movie = path / 'input.mp4'
    encode(movie, frames, w, fps)
    # The inference module receives only the encoded video. No label file is
    # created until after predictions are saved. Estimate uses camera survey only.
    prediction = predict(movie)
    save(path/'prediction.json', prediction)
    survey = {k: labels['camera'][k] for k in ('f','cx','cy','height','distance','pitch')}
    estimates = estimate(prediction, survey)
    save(path/'estimate.json', estimates)
    save(path/'truth.json', labels)
    metrics = score(labels, prediction, w)
    errors = {k: abs(estimates[k]-labels[k]) for k in ('speed','angle','carry')} if (
        estimates and labels['impact'] is not None) else {}
    row = dict(id=i+1, seed=seed, scene=scene, night=labels['night'], variant=variant,
               width=w, fps=fps, **metrics, errors=errors,
               video_sha256=digest(movie), prediction_sha256=digest(path/'prediction.json'))
    save(path/'score.json', row)
    return row


def summary(rows):
    positives = [r for r in rows if r['scene'] != 'empty']
    negatives = [r for r in rows if r['scene'] == 'empty']
    tp, fp = (sum(r[k] for r in rows) for k in ('tp','fp'))
    report = dict(n=len(rows), passed=sum(r['passed'] for r in rows), shots=len(positives),
                  empty=len(negatives), tp=tp, fp=fp, fn=len(positives)-tp,
                  precision=tp/max(1, tp+fp), recall=tp/max(1, len(positives)),
                  false_rate=sum(not r['passed'] for r in negatives)/max(1,len(negatives)),
                  coverage=sum(r['coverage'] or 0 for r in positives)/max(1,len(positives)),
                  visible=sum(r['visible'] for r in rows), missed=sum(r['missed'] for r in rows))
    for key in ('speed','angle','carry'):
        vals = [r['errors'][key] for r in positives if key in r['errors']]
        report[key] = dict(availability=len(vals)/max(1,len(positives)),
                           mae=float(np.mean(vals)) if vals else None,
                           p95=float(np.percentile(vals,95)) if vals else None)
    return report


def export(directory, rows):
    cases = []
    for r in rows:
        p = directory / f"{r['id']:04d}"
        name = r['scene']+'.mp4'
        shutil.copyfile(p/'input.mp4', ROOT/'viewer'/name)
        if r['scene']=='straight':
            shutil.copyfile(p/'input.mp4', ROOT/'ios/Resources/Practice.mp4')
        truth = json.loads((p/'truth.json').read_text())
        for frame in truth['frames']:
            frame.pop('xyz')
        cases.append(dict(scene=r['scene'], video=name, width=r['width'], height=r['width']*16//9,
                          fps=r['fps'], truth=truth, score=r, estimate=json.loads((p/'estimate.json').read_text()),
                          prediction=json.loads((p/'prediction.json').read_text())))
    (ROOT/'viewer/data.js').write_text('window.CASES='+json.dumps(cases,allow_nan=False)+';\n')


def run(suite, jobs, revision):
    start, size = SUITES[suite]
    if suite in ('holdout','final'):
        start += 100000 * revision
    directory = ROOT/'runs'/f'{suite}-{start}'
    if directory.exists():
        # Keep older evidence and ensure old answers cannot be read on reruns.
        from time import time_ns
        directory.rename(directory.with_name(f'{directory.name}-prior-{time_ns()}'))
    directory.mkdir(parents=True)
    sources = sorted([*ROOT.glob('tracking/*.*'), *ROOT.glob('sandbox/*.py'), *ROOT.glob('evaluation/*.py')])
    snapshot = {str(f.relative_to(ROOT)):digest(f) for f in sources}
    print(suite, 'seed', start, 'count', size, flush=True)
    with ProcessPoolExecutor(jobs) as pool:
        rows = []
        for r in pool.map(one, ((suite,directory,i,start+i) for i in range(size))):
            rows.append(r)
            if not r['passed'] or len(rows)%100==0 or size<=30:
                print(r['id'], r['scene'], 'PASS' if r['passed'] else 'FAIL',
                      f"{r['correct']}/{r['visible']}", flush=True)
    totals = summary(rows)
    ok = (totals['precision'] >= .95 and totals['recall'] >= .95 and
          totals['false_rate'] <= .02 and totals['coverage'] >= .90)
    if suite in ('final','demo','smoke'):
        ok = ok and totals['passed']==size
    if snapshot != {str(f.relative_to(ROOT)):digest(f) for f in sources}:
        raise RuntimeError('Source files changed during evaluation')
    result = dict(suite=suite, start=start, accepted=ok, summary=totals,
                  groups={s: summary([r for r in rows if r['scene']==s]) for s in SCENES},
                  sources=snapshot, cases=rows)
    save(directory/'report.json', result)
    print(json.dumps(totals), 'ACCEPT' if ok else 'REJECT', flush=True)
    if suite=='demo' and ok:
        export(directory, rows)
    return ok


if __name__ == '__main__':
    cli = argparse.ArgumentParser()
    cli.add_argument('suite', choices=[*SUITES,'batch'])
    cli.add_argument('--jobs', type=int, default=4)
    cli.add_argument('--revision', type=int, default=0, choices=range(1000), metavar='0..999')
    args = cli.parse_args()
    suites = ['dev','validation','holdout'] if args.suite=='batch' else [args.suite]
    for name in suites:
        if not run(name, args.jobs, args.revision):
            sys.exit(1)
