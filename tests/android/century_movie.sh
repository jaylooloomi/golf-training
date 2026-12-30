#!/usr/bin/env bash
set -eu
cd "$(dirname "$0")/../.."
dir=.build/bench
mkdir -p "$dir"
: >"$dir/playlist"
for scene in straight left right occlusion clutter; do
  ffmpeg -loglevel error -y -i viewer/$scene.mp4 -vf 'fps=30,tpad=start=27:start_mode=clone' -an -c:v libx264 -crf 15 -preset veryfast -threads 3 "$dir/$scene.mp4"
done
for n in {1..20}; do
  for scene in straight left right occlusion clutter; do
    echo "file '$scene.mp4'" >>"$dir/playlist"
  done
done
ffmpeg -loglevel error -y -f concat -safe 0 -i "$dir/playlist" -c copy "$dir/hundred.mp4"
