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
