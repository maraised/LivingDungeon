#!/usr/bin/env python3
"""Generate the small procedural overlay textures for the living-dungeon test.

  game/assets/textures/blood_splat.png   organic dark-red splat with alpha
  game/assets/textures/contact_shadow.png soft black blob with alpha

No third-party libraries; PNGs are written with zlib + struct.
"""
import math
import os
import random
import struct
import zlib

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
OUT = os.path.join(ROOT, "game", "assets", "textures")


def write_png(path, w, h, pixels):
    """pixels: bytearray of RGBA rows (w*h*4)."""
    raw = bytearray()
    stride = w * 4
    for y in range(h):
        raw.append(0)
        raw.extend(pixels[y * stride:(y + 1) * stride])

    def chunk(tag, data):
        c = struct.pack(">I", len(data)) + tag + data
        return c + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)

    png = (
        b"\x89PNG\r\n\x1a\n"
        + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0))
        + chunk(b"IDAT", zlib.compress(bytes(raw), 9))
        + chunk(b"IEND", b"")
    )
    with open(path, "wb") as f:
        f.write(png)


def make_splat(path, size=256, seed=7):
    rnd = random.Random(seed)
    shapes = []  # (cx, cy, radius, strength, colour)
    # central irregular pool
    for _ in range(9):
        a = rnd.uniform(0, math.tau)
        d = rnd.uniform(0, 26)
        shapes.append((size / 2 + math.cos(a) * d, size / 2 + math.sin(a) * d,
                       rnd.uniform(22, 40), 1.0, (0.36, 0.018, 0.02)))
    # radiating droplets and streaks
    for i in range(46):
        a = rnd.uniform(0, math.tau)
        d = rnd.uniform(42, 110)
        r = rnd.uniform(2.0, 11.0) * (1.0 - d / 190.0)
        cx = size / 2 + math.cos(a) * d
        cy = size / 2 + math.sin(a) * d
        shapes.append((cx, cy, max(2.0, r), rnd.uniform(0.75, 1.0), (0.34, 0.02, 0.02)))
        if i % 5 == 0:  # a streak from the pool toward the droplet
            for k in range(1, 6):
                t = k / 6.0
                shapes.append((size / 2 + math.cos(a) * (d * 0.55 + 30 * 0.25 * t),
                               size / 2 + math.sin(a) * (d * 0.55 + 30 * 0.25 * t),
                               max(1.5, r * 0.55 * (1.0 - t * 0.6)), 0.85, (0.33, 0.018, 0.018)))
    # very fine specks
    for _ in range(70):
        a = rnd.uniform(0, math.tau)
        d = rnd.uniform(30, 122)
        shapes.append((size / 2 + math.cos(a) * d, size / 2 + math.sin(a) * d,
                       rnd.uniform(1.0, 2.4), 0.9, (0.3, 0.015, 0.015)))

    pix = bytearray(size * size * 4)
    half = size / 2.0
    for y in range(size):
        for x in range(size):
            px, py = x + 0.5, y + 0.5
            # coarse grid lookup would be faster; 256x256 x ~130 shapes is fine for a one-off
            best_a = 0.0
            best_col = (0.36, 0.018, 0.02)
            for cx, cy, r, strength, col in shapes:
                dx = px - cx
                dy = py - cy
                if abs(dx) > r + 1.5 or abs(dy) > r + 1.5:
                    continue
                d2 = dx * dx + dy * dy
                rr = r * r
                if d2 >= rr + r * 2.0:
                    continue
                d = math.sqrt(d2)
                # soft 1.6 px edge
                a = max(0.0, min(1.0, (r - d + 0.8) / 1.8)) * strength
                if a > best_a:
                    best_a = a
                    best_col = col
            i = (y * size + x) * 4
            # small brightness variation so the pool is not flat
            n = 0.85 + 0.15 * math.sin(px * 0.21 + math.sin(py * 0.17) * 2.0)
            pix[i] = int(max(0, min(1, best_col[0] * n)) * 255)
            pix[i + 1] = int(max(0, min(1, best_col[1] * n)) * 255)
            pix[i + 2] = int(max(0, min(1, best_col[2] * n)) * 255)
            pix[i + 3] = int(best_a * 235)
    write_png(path, size, size, pix)


def make_shadow(path, size=64):
    pix = bytearray(size * size * 4)
    for y in range(size):
        for x in range(size):
            dx = (x + 0.5) / size * 2 - 1
            dy = (y + 0.5) / size * 2 - 1
            d = math.sqrt(dx * dx + dy * dy)
            a = max(0.0, 1.0 - d) ** 1.9
            i = (y * size + x) * 4
            pix[i] = 0
            pix[i + 1] = 0
            pix[i + 2] = 0
            pix[i + 3] = int(a * 255)
    write_png(path, size, size, pix)


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    make_splat(os.path.join(OUT, "blood_splat.png"))
    make_shadow(os.path.join(OUT, "contact_shadow.png"))
    print("wrote blood_splat.png and contact_shadow.png to", OUT)
