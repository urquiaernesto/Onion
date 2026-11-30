import struct, sys, zlib
W, H = 640, 480
def frame(path):
    raw = open(path, "rb").read()[: W * H * 4]
    px = [raw[i:i+3][::-1] for i in range(0, len(raw), 4)]
    return px[::-1]
def bmp(path):
    b = open(path, "rb").read()
    off = struct.unpack_from("<I", b, 10)[0]; bpp = struct.unpack_from("<H", b, 28)[0] // 8
    h = struct.unpack_from("<i", b, 22)[0]
    stride = (W * bpp + 3) & ~3
    rows = []
    for y in range(H):
        sy = (H - 1 - y) if h > 0 else y
        r = b[off + sy * stride: off + sy * stride + W * bpp]
        rows += [bytes(r[i:i+3][::-1]) for i in range(0, W * bpp, bpp)]
    return rows
def write_png(path, px, w, h):
    rows = b"".join(b"\0" + b"".join(px[y*w:(y+1)*w]) for y in range(h))
    def chunk(t, d):
        return struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d))
    open(path, "wb").write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0)) + chunk(b"IDAT", zlib.compress(rows, 6)) + chunk(b"IEND", b""))
bg = bmp("bg.bmp")
c, r = frame("c-page1.raw"), frame("rust-page1.raw")
def bbox(f, x0, y0, x1, y1):
    xs = [x for y in range(y0, y1) for x in range(x0, x1) if f[y*W+x] != bg[y*W+x]]
    ys = [y for y in range(y0, y1) for x in range(x0, x1) if f[y*W+x] != bg[y*W+x]]
    return (min(xs), min(ys), max(xs), max(ys)) if xs else None
bands = {"mileage": (470, 4, 640, 52), "pages": (540, 425, 640, 478)}
for row in range(4):
    bands[f"row{row+1} number"] = (0, 72 + 90*row, 58, 130 + 90*row)
    bands[f"row{row+1} name"] = (150, 72 + 90*row, 640, 114 + 90*row)
    bands[f"row{row+1} details"] = (150, 115 + 90*row, 640, 148 + 90*row)
print(f"{'band':16} {'C  (x0,y0,x1,y1)':24} {'Rust':24}")
for k, b in bands.items():
    print(f"{k:16} {str(bbox(c, *b)):24} {str(bbox(r, *b)):24}")
# thumbnails + background identical?
same_thumbs = all(c[y*W+x] == r[y*W+x] for y in range(60, 420) for x in range(60, 145))
print("thumbnail column identical:", same_thumbs)
# zoomed crop: C on top, Rust below, 3x
def crop(f, x0, y0, x1, y1, z):
    out = []
    for y in range(y0, y1):
        line = []
        for x in range(x0, x1):
            line += [f[y*W+x]] * z
        out += line * z
    return out, (x1-x0)*z, (y1-y0)*z
for name, box in {"zoom-name": (20, 66, 233, 140), "zoom-cjk": None}.items():
    if box is None: continue
    a, w, h = crop(c, *box, 3); b2, _, _ = crop(r, *box, 3)
    sep = [bytes([255, 0, 255])] * (w * 3)
    write_png(name + ".png", a + sep + b2, w, 2*h + 3)
c3, r3 = frame("c-page3-raw.raw"), frame("rust-page2-raw.raw")
box = (20, 156, 233, 320)
a, w, h = crop(c3, *box, 3); b2, _, _ = crop(r3, *box, 3)
write_png("zoom-cjk.png", a + [bytes([255, 0, 255])] * (w * 3) + b2, w, 2*h + 3)
d = [max(abs(x-y) for x, y in zip(p, q)) for p, q in zip(c3, r3)]
print("page 2 raw names: differing", sum(1 for v in d if v), "over 64:", sum(1 for v in d if v > 64))
