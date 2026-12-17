"""Turns a font into the letters MapLibre draws on the map (signed distance fields, 24 px).

    python scripts/style/glyphs.py <font.ttf> <folder>

Writes <folder>/0-255.pbf, 256-511.pbf and 8192-8447.pbf: Spanish and the rest of western Europe, and punctuation.
Needs Pillow, numpy and scipy. The last part of the folder is the name the styles use for the font.
"""

import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFont
from scipy.ndimage import distance_transform_edt

SCALE, SIZE, BUFFER, RADIUS, CUTOFF = 8, 24, 3, 8, 0.25


def varint(n: int) -> bytes:
    out = b""
    while True:
        part, n = n & 127, n >> 7
        out += bytes([part | (128 if n else 0)])
        if not n:
            return out


def field(number: int, value: "int | bytes") -> bytes:
    if isinstance(value, bytes):
        return varint(number << 3 | 2) + varint(len(value)) + value
    return varint(number << 3) + varint(value)


def signed(n: int) -> int:
    return n << 1 if n >= 0 else (-n << 1) - 1


def glyph(font: ImageFont.FreeTypeFont, code: int) -> bytes:
    char = chr(code)
    width, height = font.getmask(char).size
    advance = round(font.getlength(char) / SCALE)
    if code == 32:
        return field(3, field(1, code) + b"".join(field(i, 0) for i in (3, 4, 5, 6)) + field(7, advance))
    if not width or not height:
        return b""
    x0, y0, x1, y1 = font.getbbox(char, anchor="ls")
    left, top = int(np.floor(x0 / SCALE)), int(np.floor(y0 / SCALE))
    w, h = int(np.ceil(x1 / SCALE)) - left, int(np.ceil(y1 / SCALE)) - top
    image = Image.new("L", ((w + 2 * BUFFER) * SCALE, (h + 2 * BUFFER) * SCALE))
    ImageDraw.Draw(image).text(((BUFFER - left) * SCALE, (BUFFER - top) * SCALE), char, fill=255, font=font, anchor="ls")
    inside = np.asarray(image) > 127
    far = (distance_transform_edt(~inside) - distance_transform_edt(inside)) / SCALE
    far = far.reshape(h + 2 * BUFFER, SCALE, w + 2 * BUFFER, SCALE).mean((1, 3))
    pixels = np.clip(np.round(255 - 255 * (far / RADIUS + CUTOFF)), 0, 255).astype(np.uint8).tobytes()
    return field(3, field(1, code) + field(2, pixels) + field(3, w) + field(4, h) + field(5, signed(left))
                 + field(6, signed(-top - 26)) + field(7, advance))


def main() -> None:
    source, folder = sys.argv[1:3]
    font = ImageFont.truetype(source, SIZE * SCALE)
    os.makedirs(folder, exist_ok=True)
    for start in (0, 256, 8192):
        glyphs = b"".join(glyph(font, code) for code in range(max(start, 32), start + 256))
        stack = field(1, os.path.basename(os.path.normpath(folder)).encode()) + field(2, f"{start}-{start + 255}".encode()) + glyphs
        with open(os.path.join(folder, f"{start}-{start + 255}.pbf"), "wb") as out:
            out.write(field(1, stack))


if __name__ == "__main__":
    main()
