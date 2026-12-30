#!/usr/bin/env bash
# Build the 50-minute file from 5 distinct shots. Keep the tee still between swings.
set -eu
cd "$(dirname "$0")/../.."
dir=.build/bench/endurance
mkdir -p "$dir"
: >"$dir/playlist"
for scene in straight left right occlusion clutter; do
  ffmpeg -loglevel error -y -i viewer/$scene.mp4 -vf 'fps=30,scale=720:1280,tpad=start=873:start_mode=clone' -an -c:v libx264 -crf 15 -preset veryfast -threads 3 "$dir/$scene.mp4"
done
for n in {1..20}; do
  for scene in straight left right occlusion clutter; do
    echo "file '$scene.mp4'" >>"$dir/playlist"
  done
done
ffmpeg -loglevel error -y -f concat -safe 0 -i "$dir/playlist" -c copy "$dir/fifty.mp4"
python3 tests/android/century.py "$1" endurance
