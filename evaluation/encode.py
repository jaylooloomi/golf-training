import av


def encode(movie, images, width, fps, crf=17):
    with av.open(str(movie), 'w') as out:
        stream = out.add_stream('libx264', rate=fps)
        stream.width, stream.height = width, width*16//9
        stream.pix_fmt = 'yuv420p'
        stream.options = {'crf': str(crf), 'preset': 'ultrafast', 'threads': '1'}
        for image in images:
            frame = av.VideoFrame.from_ndarray(image, format='gray' if image.ndim == 2 else 'bgr24')
            for packet in stream.encode(frame):
                out.mux(packet)
        for packet in stream.encode():
            out.mux(packet)
