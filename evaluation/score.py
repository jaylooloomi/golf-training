"""Strict temporal matching; no nearest-frame substitution or dropped misses."""
import math

import numpy as np


def score(truth, prediction, width):
    errors = []
    hit = truth['impact']
    detected = prediction['hits']
    observed = 0
    correct = 0
    for ref, pred in zip(truth['frames'], prediction['frames'], strict=True):
        if abs(ref['t'] - pred['t']) > .0001:
            raise ValueError('PTS mismatch')
        observed += pred['x'] is not None
        if hit is None or not (hit <= ref['t'] <= hit + .5 and ref['visible']):
            continue
        err = None
        if pred['x'] is not None:
            err = math.hypot(pred['x']-ref['x'], pred['y']-ref['y']) * 1080/width
            correct += err <= 5
        errors.append(err)
    matched = [v for v in errors if v is not None]
    coverage = correct / len(errors) if errors else None
    delta = min((abs(t-hit) for t in detected), default=None) if hit is not None else None
    tp = int(delta is not None and delta <= .1)
    passed = not observed and not detected if hit is None else (
        len(detected) == tp == 1 and coverage is not None and coverage >= .9)
    return dict(passed=passed, coverage=coverage, p95=float(np.percentile(matched, 95)) if matched else None,
                visible=len(errors), correct=correct, missed=len(errors)-len(matched),
                observed=observed, delay_ms=delta*1000 if delta is not None else None,
                tp=tp, fp=len(detected)-tp, fn=int(hit is not None)-tp)
