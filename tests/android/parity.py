"""Compare the Android JNI path to the Swift replay with unaligned Y rows."""
from pathlib import Path
import subprocess
import math
import numpy as np
import av
import sys
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from parity import replay


def run(movie, angle):
    command = ['java', '-cp', '.build', 'com.jaylooloomi.fairway.MainActivity', str(angle)]
    with subprocess.Popen(command, stdin=subprocess.PIPE, stdout=subprocess.PIPE) as task:
        with av.open(str(movie)) as film:
            for frame in film.decode(video=0):
                y = frame.to_ndarray(format='yuv420p')[:frame.height, :]
                rows = np.rot90(y, angle // 90)
                task.stdin.write(np.pad(rows, ((0, 0), (0, 16))).tobytes())
        task.stdin.close()
        output = [line.split() for line in task.stdout]
        assert task.wait() == 0
        return output


for clip in sorted(Path('viewer').glob('*.mp4')):
    reference = replay(clip, False)
    target = {i: r['ball'] for i, r in enumerate(reference['samples']) if 'ball' in r}
    for rotation in range(0, 360, 90):
        results = run(clip, rotation)
        assert [int(row[0]) for row in results] == list(target), (clip, rotation)
        assert sum(int(r[1]) == 2 for r in results) == len(reference['hits'])
        for index, _, x, y in results:
            ball = target[int(index)]
            assert math.hypot(float(x)-ball['x'], float(y)-ball['y']) < 1
        print(clip.name, rotation, len(results), 'observations')
