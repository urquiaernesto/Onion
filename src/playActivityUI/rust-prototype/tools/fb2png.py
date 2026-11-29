#!/usr/bin/env python3
"""PROTOTYPE. Turn a raw /dev/fb0 dump from the Miyoo Mini Plus into a PNG.

usage: fb2png.py <fb0.raw> <out.png> [other.raw]

The framebuffer is 640x480 BGRA, several buffers one after another, stored
rotated 180 degrees. With a second dump it also prints how far the two frames
are apart and writes <out>.diff.png (differing pixels in white).
"""
import struct
import sys
import zlib

W, H = 640, 480


def frame(path):
    raw = open(path, "rb").read()[: W * H * 4]
    px = [raw[i : i + 3][::-1] for i in range(0, len(raw), 4)]  # BGRA -> RGB
    return px[::-1]  # rotate 180


def write_png(path, px):
    rows = b"".join(b"\0" + b"".join(px[y * W : (y + 1) * W]) for y in range(H))

    def chunk(tag, data):
        body = tag + data
        return struct.pack(">I", len(data)) + body + struct.pack(">I", zlib.crc32(body))

    with open(path, "wb") as f:
        f.write(b"\x89PNG\r\n\x1a\n")
        f.write(chunk(b"IHDR", struct.pack(">IIBBBBB", W, H, 8, 2, 0, 0, 0)))
        f.write(chunk(b"IDAT", zlib.compress(rows, 6)))
        f.write(chunk(b"IEND", b""))


a = frame(sys.argv[1])
write_png(sys.argv[2], a)
if len(sys.argv) > 3:
    b = frame(sys.argv[3])
    deltas = [max(abs(x - y) for x, y in zip(p, q)) for p, q in zip(a, b)]
    differing = sum(1 for d in deltas if d)
    big = sum(1 for d in deltas if d > 64)
    print(f"pixels differing: {differing} of {W * H} ({100 * differing / (W * H):.2f}%)")
    print(f"pixels differing by more than 64/255 in a channel: {big}")
    print(f"largest channel difference: {max(deltas)}")
    write_png(sys.argv[2] + ".diff.png", [bytes([255 if d > 16 else 0] * 3) for d in deltas])
