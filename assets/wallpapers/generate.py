#!/usr/bin/env python3
"""Render the ink theme's dot-matrix wallpapers from its two palettes.

One 1920x1080 PNG per tone. The motif is a Bayer-dithered enso: a dense ring
with a brush gap, a faint wash inside, a sparse accent arc outside and a light
grain everywhere, so the image reads as an e-ink halftone rather than a
gradient. Dots are drawn as hard discs on a fixed grid -- no anti-aliasing,
because the point is the matrix.

    generate.py [--themes DIR] [--out DIR] [--check]

--check writes nothing: it re-renders in memory and fails when the committed
PNGs no longer match the palettes (the theme test runs it that way).
"""
import argparse
import math
import struct
import sys
import tomllib
import zlib
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
WIDTH, HEIGHT = 1920, 1080
CELL = 6
DOT_RADIUS = 2.0
SCHEME = "ink"

BAYER = [
    [0, 32, 8, 40, 2, 34, 10, 42],
    [48, 16, 56, 24, 50, 18, 58, 26],
    [12, 44, 4, 36, 14, 46, 6, 38],
    [60, 28, 52, 20, 62, 30, 54, 22],
    [3, 35, 11, 43, 1, 33, 9, 41],
    [51, 19, 59, 27, 49, 17, 57, 25],
    [15, 47, 7, 39, 13, 45, 5, 37],
    [63, 31, 55, 23, 61, 29, 53, 21],
]


def rgb(value):
    value = value.strip().lstrip("#")
    return tuple(int(value[i : i + 2], 16) for i in (0, 2, 4))


def read_palette(path):
    data = tomllib.loads(path.read_text())
    return {
        "background": rgb(data["background"]),
        "foreground": rgb(data["foreground"]),
        "accent": rgb(data["accent"]),
        "mode": data.get("mode", "dark"),
    }


def mix(a, b, t):
    return tuple(round(x + (y - x) * t) for x, y in zip(a, b))


def density(x, y, width, height):
    """The enso field at pixel (x, y): ring, inner wash, gap and grain.

    Tuned to stay barely-there, like a faint print on paper: the ring is thin
    and never fully dense, and the wash and grain are only hints.
    """
    cx, cy = 0.5 * width, 0.5 * height
    radius = 0.19 * height
    dx, dy = x - cx, y - cy
    r = math.hypot(dx, dy) / radius
    angle = math.atan2(-dy, dx)

    ring = math.exp(-(((r - 1.0) / 0.12) ** 2))
    # The brush gap sits in the upper right, where an enso is left open.
    gap = math.exp(-(((angle - 0.85) / 0.30) ** 2))
    ring *= (1.0 - 0.92 * gap) * 0.55

    wash = 0.05 * max(0.0, 1.0 - r) ** 2
    grain = 0.008

    # A broken outer arc carries the accent dots.
    accent = math.exp(-(((r - 1.18) / 0.04) ** 2)) * 0.30
    accent *= 1.0 - 0.85 * math.exp(-(((angle + 2.1) / 0.8) ** 2))

    return min(1.0, ring + wash + grain), min(1.0, accent)


def hash01(x, y, salt):
    """A deterministic 0..1 value per cell, so runs never differ."""
    n = (x * 374761393 + y * 668265263 + salt * 2246822519) & 0xFFFFFFFF
    n = (n ^ (n >> 13)) * 1274126177 & 0xFFFFFFFF
    return ((n ^ (n >> 16)) & 0xFFFF) / 0xFFFF


def disc(cx, cy, radius):
    """Pixel offsets of a hard disc, used as a stamp."""
    span = int(math.ceil(radius))
    offsets = []
    for oy in range(-span, span + 1):
        for ox in range(-span, span + 1):
            if ox * ox + oy * oy <= radius * radius:
                offsets.append((ox, oy))
    return offsets


def render(palette):
    width, height = WIDTH, HEIGHT
    bg, accent = palette["background"], palette["accent"]
    # The motif sits only a step away from the paper, never full contrast.
    fg = mix(palette["foreground"], bg, 0.30)
    accent = mix(accent, bg, 0.15)
    pixels = bytearray(bytes(bg) * width * height)
    stamp = disc(0, 0, DOT_RADIUS)

    def put(px, py, colour):
        if 0 <= px < width and 0 <= py < height:
            at = (py * width + px) * 3
            pixels[at : at + 3] = bytes(colour)

    for gy in range(height // CELL):
        for gx in range(width // CELL):
            x, y = gx * CELL + CELL // 2, gy * CELL + CELL // 2
            threshold = BAYER[gy % 8][gx % 8] / 64.0
            level, accent_level = density(x, y, width, height)
            colour = None
            if level > threshold:
                colour = fg
            if accent_level > threshold and hash01(gx, gy, 7) < 0.85:
                colour = accent
            if colour is None:
                continue
            for ox, oy in stamp:
                put(x + ox, y + oy, colour)
    return bytes(pixels)


def png(width, height, pixels):
    def chunk(tag, data):
        body = tag + data
        return struct.pack(">I", len(data)) + body + struct.pack(">I", zlib.crc32(body) & 0xFFFFFFFF)

    stride = width * 3
    raw = b"".join(b"\x00" + pixels[y * stride : (y + 1) * stride] for y in range(height))
    header = struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0)
    return (
        b"\x89PNG\r\n\x1a\n"
        + chunk(b"IHDR", header)
        + chunk(b"IDAT", zlib.compress(raw, 9))
        + chunk(b"IEND", b"")
    )


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument(
        "--themes",
        type=Path,
        default=ROOT / "config" / "theme" / "themes",
    )
    parser.add_argument(
        "--out",
        type=Path,
        default=ROOT / "assets" / "wallpapers" / SCHEME,
    )
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args(argv)

    failures = []
    for tone in ("dark", "light"):
        palette = read_palette(args.themes / f"{SCHEME}-{tone}.toml")
        if (palette["mode"] == "light") != (sum(palette["background"]) > 3 * 127):
            failures.append(f"{SCHEME}-{tone}.toml: mode does not match background")
            continue
        data = png(WIDTH, HEIGHT, render(palette))
        path = args.out / f"{tone}.png"
        if args.check:
            if not path.is_file() or path.read_bytes() != data:
                failures.append(f"{path}: stale, rerun {Path(__file__).name}")
            continue
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(data)
        print(f"rendered {path}")

    for failure in failures:
        print(failure, file=sys.stderr)
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
