"""Offline camera sensitivity on the fixed validation set only.

Run from the repository root after generating runs/validation-20000:
    python3 tests/calibration_sensitivity.py
Reuses the frozen observations in every condition. All non-empty shots count
towards availability. MAE and P95 are conditional on a returned estimate.
"""
from hashlib import sha256
import json
from pathlib import Path
import sys

import numpy as np

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
from evaluation.estimate import estimate

SET = ROOT / "runs/validation-20000"
UNITS = {"speed": "m/s", "angle": "deg", "carry": "yd"}
PERTURBATIONS = [("height", .05, "m"), ("distance", .10, "m"),
                 ("f", 5, "%"), ("pitch", 2, "deg")]


def load():
    report = json.loads((SET / "report.json").read_bytes())
    if (report["suite"] != "validation" or report["start"] != 20000
            or len(report["cases"]) != 200):
        raise ValueError("Expected the fixed validation set with 200 clips")
    src = "evaluation/estimate.py"
    if sha256((ROOT / src).read_bytes()).hexdigest() != report["sources"][src]:
        raise ValueError("Estimator changed since validation")
    shots = []
    checksum = sha256()
    for i, row in enumerate(report["cases"]):
        if row["seed"] != 20000+i or row["id"] != i+1:
            raise ValueError("Unexpected validation order")
        directory = SET / f"{i+1:04d}"
        prediction = (directory / "prediction.json").read_bytes()
        truth = (directory / "truth.json").read_bytes()
        if sha256(prediction).hexdigest() != row["prediction_sha256"]:
            raise ValueError(f"Changed prediction at {directory}")
        checksum.update(sha256(prediction).digest())
        checksum.update(sha256(truth).digest())
        ref = json.loads(truth)
        if (row["scene"] == "empty") != (ref["impact"] is None):
            raise ValueError(f"Inconsistent shot label at {directory}")
        if ref["impact"] is not None:
            shots.append((json.loads(prediction), ref))
    if len(shots) != 160:
        raise ValueError("Expected 160 shots and 40 empty clips")
    return shots, report, checksum.hexdigest()


def measure(shots, field=None, delta=0, unit=None):
    errors = []
    for prediction, ref in shots:
        camera = ref["camera"].copy()
        if field is not None:
            camera[field] += camera[field]*delta/100 if unit == "%" else delta
        result = estimate(prediction, camera)
        if result is not None:
            errors.append([abs(result[k]-ref[k]) for k in UNITS])
    metrics = {}
    for j, name in enumerate(UNITS):
        v = [row[j] for row in errors]
        metrics[name] = dict(mae=float(np.mean(v)) if v else None,
                             p95=float(np.percentile(v, 95)) if v else None)
    return dict(parameter=field, delta=delta, delta_unit=unit,
                outputs=len(errors), availability=len(errors)/len(shots), **metrics)


def main():
    shots, report, checksum = load()
    baseline = measure(shots)
    for name in UNITS:
        for key in ("mae", "p95", "availability"):
            actual = baseline["availability"] if key == "availability" else baseline[name][key]
            if not np.isclose(actual, report["summary"][name][key], atol=1e-7, rtol=1e-6):
                raise ValueError(f"Calibration baseline mismatch: {name} {key}")
    rows = [baseline]
    for field, magnitude, unit in PERTURBATIONS:
        for sign in (-1, 1):
            rows.append(measure(shots, field, sign*magnitude, unit))
    payload = dict(suite=SET.name, clips=200, shots=len(shots), excluded_empty=40,
                   inputs_sha256=checksum, units=UNITS,
                   method="Frozen predictions, one camera perturbation per row. "
                          "First row uses correct calibration. Availability uses all shots. "
                          "MAE and linear P95 use absolute errors on returned estimates only.",
                   conditions=rows)
    output = ROOT / "reports/calibration.json"
    output.parent.mkdir(exist_ok=True)
    output.write_text(json.dumps(payload, indent=2, allow_nan=False) + "\n")
    for row in rows:
        print(row["parameter"], row["delta"], row["outputs"],
              *(f"{row[k]['mae']:.2f}/{row[k]['p95']:.2f}" for k in UNITS))


if __name__ == "__main__":
    main()
