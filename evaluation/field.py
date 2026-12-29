"""Score offline field CSVs without confusing unlabelled clips with negatives."""
import argparse
import csv
import json
from math import ceil, isfinite
from pathlib import Path

TARGETS = dict(day=100, backlight=100, night=100, cloudy=50, indoor=50,
               clubs=100, devices=100, empty=100)


def field_report(rows):
    buckets = {name: 0 for name in TARGETS}
    seen, timings = set(), []
    positives = negatives = found = false = manual = unreviewed = 0
    visible = covered = 0
    for entry in rows:
        key = (entry['device'], entry['id'])
        if key in seen:
            raise ValueError(f"Duplicate clip {key}")
        seen.add(key)
        if not entry['actual'].strip():
            unreviewed += 1
            continue
        actual, hits = int(entry['actual']), int(entry['hits'])
        ms = float(entry['ms'])
        if min(hits, actual, ms) < 0 or not isfinite(ms):
            raise ValueError(f"Invalid counts {key}")
        if actual > 1:
            # Total counts do not establish that individual events line up.
            manual += 1
            continue
        timings.append(ms)
        bucket = entry.get('cohort', '')
        if bucket:
            if bucket not in TARGETS or (bucket == 'empty') != (actual == 0):
                raise ValueError(f"Invalid cohort {key}")
            buckets[bucket] += 1
        if actual:
            positives += 1
            found += int(hits == 1)
            if entry.get('visible', ''):
                v, c = int(entry['visible']), int(entry['covered'])
                if not 0 <= c <= v:
                    raise ValueError(f"Invalid frame labels {key}")
                covered += c
                visible += v
        else:
            negatives += 1
            false += int(hits > 0)
    timings.sort()
    return dict(total=len(seen), unreviewed=unreviewed, multi_excluded=manual,
                positive=positives, empty=negatives,
                single_hit_rate=found/positives if positives else None,
                false_positive_rate=false/negatives if negatives else None,
                annotated_frames=visible, coverage=covered/visible if visible else None,
                analysis_p95_ms=timings[ceil(.95*len(timings))-1] if timings else None,
                remaining={k: max(0, v-buckets[k]) for k, v in TARGETS.items()})


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('csv', type=Path)
    with parser.parse_args().csv.open(encoding='utf-8-sig', newline='') as src:
        print(json.dumps(field_report(csv.DictReader(src)), indent=2))
