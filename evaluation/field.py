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
    required = ('device', 'id', 'actual', 'hits', 'ms')
    if isinstance(rows, csv.DictReader):
        header = rows.fieldnames or []
        for name in required:
            if name not in header:
                raise ValueError(f"第 1 列：缺少 {name}")
        for name in header:
            if not name or header.count(name) != 1:
                raise ValueError(f"第 1 列：欄名無效或重複 {name!r}")

    for index, entry in enumerate(rows, 2):
        line = getattr(rows, 'line_num', index)

        def invalid(name):
            raise ValueError(f"第 {line} 列：{name} 無效")

        def integer(name):
            value = str(entry.get(name, '')).strip()
            if not value.isascii() or not value.isdecimal() or len(value) > 18:
                invalid(name)
            return int(value)

        if None in entry:
            invalid('多餘欄位')
        for name, value in entry.items():
            if value is None:
                raise ValueError(f"第 {line} 列：欄數不足，缺少 {name}")
        for name in required[:2]:
            if not str(entry.get(name, '')).strip():
                invalid(name)
        key = tuple(str(entry[name]).strip() for name in required[:2])
        if key in seen:
            invalid('重複的 device/id')
        seen.add(key)
        v, c = (str(entry.get(k, '')).strip() for k in ('visible', 'covered'))
        if v or c:
            v, c = integer('visible'), integer('covered')
            if c > v:
                invalid('covered')
        if 'actual' not in entry:
            invalid('actual')
        blank = not str(entry['actual']).strip()
        if not blank or 'hits' in entry:
            hits = integer('hits')
        if not blank or 'ms' in entry:
            try:
                ms = float(entry.get('ms', ''))
            except (ValueError, TypeError, OverflowError):
                invalid('ms')
            if ms < 0 or not isfinite(ms):
                invalid('ms')
        if blank:
            unreviewed += 1
            continue
        actual = integer('actual')
        if actual > 1:
            # Total counts do not establish that individual events line up.
            manual += 1
            continue
        timings.append(ms)
        bucket = entry.get('cohort', '')
        if bucket:
            if bucket not in TARGETS or (bucket == 'empty') != (actual == 0):
                invalid('cohort')
            buckets[bucket] += 1
        if actual:
            positives += 1
            found += int(hits == 1)
            if v:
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
    path = parser.parse_args().csv
    try:
        with path.open(encoding='utf-8-sig', newline='') as src:
            rows = csv.DictReader(src, strict=True)
            try:
                report = field_report(rows)
            except csv.Error as exc:
                message = ("CSV 引號未閉合，資料可能遭截斷"
                           if str(exc) == "unexpected end of data" else "CSV 格式錯誤")
                raise ValueError(f"第 {rows.reader.line_num} 列：{message}") from exc
    except (ValueError, OSError) as exc:
        parser.exit(1, ' '.join(str(exc).splitlines()) + '\n')
    print(json.dumps(report, indent=2))
