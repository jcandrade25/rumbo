"""Draws the icon of the app: python scripts/look/icon.py (needs Pillow)."""
from math import cos, pi, sin
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter

SIDE = 1024
K = 4  # drawn larger and reduced, for clean edges
OUT = Path(__file__).parents[2] / "App/Assets.xcassets/AppIcon.appiconset/icon.png"


def p(x, y):
    """A point of the map, leaning as streets seen while driving."""
    angle = -0.32
    x, y = x - 512, y - 512
    return ((x * cos(angle) - y * sin(angle) + 512) * K, (x * sin(angle) + y * cos(angle) + 512) * K)


def line(draw, points, colour, width):
    points = [p(*a) for a in points]
    draw.line(points, fill=colour, width=int(width * K), joint="curve")
    r = width * K / 2
    for x, y in points:
        draw.ellipse((x - r, y - r, x + r, y + r), fill=colour)


image = Image.new("RGB", (SIDE * K, SIDE * K), "#121833")
draw = ImageDraw.Draw(image)
draw.polygon([p(-400, -400), p(120, -400), p(150, 120), p(40, 520), p(150, 900), p(60, 1500), p(-400, 1500)], fill="#2a2c69")
draw.polygon([p(690, -300), p(1500, -300), p(1500, 210), p(690, 210)], fill="#0a5358")
# Blocks
for x0, x1 in ((235, 425), (525, 625), (690, 905), (970, 1300)):
    for y0, y1 in ((-260, -60), (10, 210), (290, 455), (560, 735), (800, 985), (1050, 1300)):
        if x0 >= 690 and y1 <= 210:
            continue
        shade = ("#1d2647", "#222c50", "#27335a")[(x0 * 7 + y0 * 3) % 3]
        draw.rounded_rectangle((0, 0, 1, 1), fill=shade)
        draw.polygon([p(x0, y0), p(x1, y0), p(x1, y1), p(x0, y1)], fill=shade)
for x, w in ((200, 34), (475, 52), (657, 34), (937, 34)):
    line(draw, [(x, -400), (x, 1500)], "#626478", w)
for y, w in ((-25, 30), (250, 34), (507, 56), (767, 34), (1018, 30)):
    line(draw, [(180, y), (1500, y)], "#6c6e82" if w > 50 else "#626478", w)
route = [(475, 1500), (475, 507), (937, 507), (937, -400)]
line(draw, route, "#8bfff3", 88)
line(draw, route, "#22e8cd", 68)

# The car: a white arrow in a black circle, with the four arcs of the cursor.
cx, cy = (v for v in p(475, 560))
shadow = Image.new("L", image.size, 0)
ImageDraw.Draw(shadow).ellipse((cx - 232 * K, cy - 215 * K, cx + 232 * K, cy + 249 * K), fill=150)
image.paste("#050814", mask=shadow.filter(ImageFilter.GaussianBlur(18 * K)))
draw = ImageDraw.Draw(image)
r = 212 * K
draw.ellipse((cx - r, cy - r, cx + r, cy + r), fill="#08080a")
r = 194 * K
draw.ellipse((cx - r, cy - r, cx + r, cy + r), fill="#1d1d21", outline="#3a3a41", width=6 * K)
angle = -0.32
shape = [(0, -138), (112, 122), (0, 66), (-112, 122)]
draw.polygon([(cx + (x * cos(angle) - y * sin(angle)) * K, cy + (x * sin(angle) + y * cos(angle)) * K) for x, y in shape], fill="white")
r = 292 * K
for quarter in range(4):
    middle = angle * 180 / pi + quarter * 90 - 90
    for extra, colour in ((20, "#080a10"), (0, "#ffffff")):
        e = extra / 2 * K
        draw.arc((cx - r - e, cy - r - e, cx + r + e, cy + r + e), middle - 30 - extra / 8, middle + 30 + extra / 8, fill=colour, width=(40 + extra) * K)
image.resize((SIDE, SIDE), Image.LANCZOS).save(OUT, optimize=True)
print(OUT)
