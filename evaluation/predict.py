"""Video-only entry point. No simulator imports, sidecars or labels."""
import ctypes as c
import json
import sys
from pathlib import Path

import av
import numpy as np

LIBRARY = Path(__file__).resolve().parents[1] / '.build/tracker.so'
core = c.CDLL(str(LIBRARY))
core.gt_create.argtypes = [c.c_int, c.c_int]
core.gt_create.restype = c.c_void_p
core.gt_destroy.argtypes = [c.c_void_p]
core.gt_destroy.restype = None
point = [c.POINTER(c.c_float)] * 2
core.gt_step.argtypes = [c.c_void_p, c.c_void_p, c.c_int, c.c_double, *point]
core.gt_origin.argtypes = [c.c_void_p, *point]


def predict(movie):
    frames, hits, origin = [], [], None
    x, y = c.c_float(), c.c_float()
    with av.open(str(movie)) as reader:
        stream = reader.streams.video[0]
        stream.thread_count = 1
        tracker = core.gt_create(stream.width, stream.height)
        if not tracker:
            raise ValueError('Unsupported video size/orientation')
        try:
            for frame in reader.decode(stream):
                if (frame.width, frame.height) != (stream.width, stream.height):
                    raise ValueError('Video dimensions changed')
                t = float(frame.time)
                if frames and t <= frames[-1]['t']:
                    raise ValueError('Nonmonotonic presentation times')
                image = frame.to_ndarray(format='gray')
                assert image.strides[1] == 1 and image.dtype == np.uint8
                status = core.gt_step(tracker, image.ctypes.data, image.strides[0], t, x, y)
                frames.append(dict(t=t, x=x.value if status else None, y=y.value if status else None))
                if status == 2:
                    hits.append(t)
                    if core.gt_origin(tracker, x, y):
                        origin = [x.value, y.value]
        finally:
            core.gt_destroy(tracker)
    if not frames:
        raise ValueError('Empty movie')
    return dict(frames=frames, impact=hits[0] if hits else None, hits=hits, origin=origin)


if __name__ == '__main__':
    print(json.dumps(predict(sys.argv[1]), allow_nan=False))
