"""Feed the iOS Swift wrapper the same decoded pixels and compare all events."""
import hashlib
import json
import math
from pathlib import Path
import struct
import subprocess
import sys

import av
import numpy as np


def replay(movie, rotated):
    with av.open(str(movie)) as film:
        video = film.streams.video[0]
        video.thread_count = 1
        command = ['.build/replay', str(video.width), str(video.height)]
        if rotated:
            command.append('rotated')
        with subprocess.Popen(command, stdin=subprocess.PIPE, stdout=subprocess.PIPE) as task:
            for frame in film.decode(video=0):
                pixels = frame.to_ndarray(format='gray')
                if rotated:
                    pixels = np.rot90(pixels)
                task.stdin.write(struct.pack('<d', float(frame.time)))
                task.stdin.write(pixels.tobytes())
            task.stdin.close()
            output = task.stdout.read()
            if task.wait() != 0:
                raise RuntimeError('Swift replay failed')
            return json.loads(output)


def compare(directory, rotated):
    actual = replay(directory/'input.mp4', rotated)
    expected = json.loads((directory/'prediction.json').read_text())
    if actual['hits'] != expected['hits']:
        raise ValueError(f'{directory} hit mismatch')
    errors = []
    for i, (a,b) in enumerate(zip(actual['samples'],expected['frames'],strict=True)):
        if a['time'] != b['t'] or (a.get('ball') is None) != (b['x'] is None):
            raise ValueError(f'{directory} frame {i} observation mismatch')
        if a.get('ball') is not None:
            errors.append(math.hypot(a['ball']['x']-b['x'],a['ball']['y']-b['y']))
    worst = max(errors,default=0)
    if worst > 1:
        raise ValueError(f'{directory} discrepancy {worst}px')
    return dict(clip=directory.name, frames=len(actual['samples']), observed=len(errors),
                max_error=worst, hits=actual['hits'], rotated=rotated)


if __name__ == '__main__':
    root = Path(sys.argv[1])
    cases = json.loads((root/'report.json').read_text())['cases']
    results = []
    for row in cases:
        p = root / f"{row['id']:04d}"
        for file, key in [('input.mp4','video_sha256'),('prediction.json','prediction_sha256')]:
            if hashlib.sha256((p/file).read_bytes()).hexdigest() != row[key]:
                raise ValueError(f'{p} modified {file}')
        results.append(compare(p,False))
        print(results[-1],flush=True)
    results.append(compare(root/'0001',True))
    (root/'parity.json').write_text(json.dumps(results,indent=2)+'\n')
    print('PASS:',len(cases),'videos and one extra rotation check')
