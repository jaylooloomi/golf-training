#!/usr/bin/env bash
set -eu
adb logcat -c
adb install -r probe.apk
adb shell am start -W -n com.jaylooloomi.fairway/.MainActivity
for i in $(seq 1 180); do
  adb logcat -d -s flutter:I >probe.log
  if grep -Eq 'FAIRWAY_(FAIL|DONE)' probe.log; then break; fi
  sleep 3
done
grep FAIRWAY probe.log
grep -q FAIRWAY_DONE probe.log
python3 - <<'PY'
import json
records=[json.loads(line.split('FAIRWAY_METRIC ')[1]) for line in open('probe.log') if 'FAIRWAY_METRIC ' in line]
assert len(records)==31 and records[-1]['scene']=='hundred'
assert all(0<r['ms']<3000 for r in records[:-1])
PY
