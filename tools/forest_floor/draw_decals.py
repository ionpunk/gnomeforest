"""Code-drawn forest-floor decals (Kevin 2026-11-30: generated 16x16 decals bled their background or
came out as square patches; draw the small ones in code, keep the generated twigs).

Draws native 16 x 16 RGBA decals in the floor palette of render_floor_section.gd: leaves, moss
cushions, pine needles and pebbles, several seeded variants each. Pixels are placed one by one;
nothing is scaled.

Usage: python tools/forest_floor/draw_decals.py <out_dir> [variants_per_kind]
Writes <out_dir>/<kind>/NN.png.
"""
import math
import random
import sys
from pathlib import Path

from PIL import Image

SIZE = 16
OUTLINE = (24, 28, 18, 255)
LEAF_PALETTES = [
    [(116, 67, 42), (150, 92, 50), (182, 122, 64)],    # rust
    [(94, 74, 49), (127, 99, 66), (160, 128, 84)],     # brown litter
    [(138, 104, 40), (176, 138, 58), (206, 170, 84)],  # ochre
    [(96, 52, 40), (128, 70, 50), (156, 92, 62)],      # deep red-brown
]
MOSS = [(40, 62, 30), (52, 80, 42), (69, 103, 47), (98, 133, 63), (126, 160, 80)]
NEEDLE = [(91, 70, 42), (107, 84, 52), (130, 104, 64), (74, 58, 36)]
STONE = [(70, 72, 66), (96, 98, 90), (122, 124, 114), (150, 150, 138)]


def blank():
    return Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))


def put(img, x, y, color):
    if 0 <= x < SIZE and 0 <= y < SIZE:
        img.putpixel((int(x), int(y)), tuple(color[:3]) + (255,))


def leaf(img, rnd, cx, cy, length, angle, palette):
    """One leaf: a pointed lens along `angle`, shaded light on one side, with a midrib."""
    dx, dy = math.cos(angle), math.sin(angle)
    width = length * 0.42
    for y in range(SIZE):
        for x in range(SIZE):
            u = (x + 0.5 - cx) * dx + (y + 0.5 - cy) * dy          # along the leaf
            v = -(x + 0.5 - cx) * dy + (y + 0.5 - cy) * dx         # across it
            t = u / length
            if -0.5 <= t <= 0.5:
                half = width * math.cos(t * math.pi)
                if abs(v) <= half:
                    edge = abs(v) > half - 0.9
                    shade = palette[2] if v < -0.3 else palette[1]
                    if edge:
                        shade = palette[0]
                    put(img, x, y, shade)
    for s in range(int(length)):  # midrib
        t = s / length - 0.5
        put(img, round(cx + dx * t * length - 0.5), round(cy + dy * t * length - 0.5), palette[0])


def draw_leaves(rnd):
    img = blank()
    count = rnd.choice([1, 2, 2, 3])
    for _ in range(count):
        palette = rnd.choice(LEAF_PALETTES)
        leaf(img, rnd, rnd.uniform(5.5, 10.5), rnd.uniform(5.5, 10.5), rnd.uniform(6.5, 9.5),
             rnd.uniform(0, math.pi), palette)
    return img


def draw_moss(rnd):
    img = blank()
    cx, cy = 8 + rnd.uniform(-0.8, 0.8), 8.5 + rnd.uniform(-0.5, 0.5)
    rx, ry = rnd.uniform(4.5, 6.5), rnd.uniform(3.2, 4.5)
    bumps = [(rnd.uniform(0, 2 * math.pi), rnd.uniform(0.7, 1.15)) for _ in range(6)]
    for y in range(SIZE):
        for x in range(SIZE):
            ax, ay = (x + 0.5 - cx) / rx, (y + 0.5 - cy) / ry
            r = math.hypot(ax, ay)
            a = math.atan2(ay, ax)
            wob = 1 + 0.12 * sum(math.cos(3 * (a - p)) * k for p, k in bumps) / len(bumps)
            if r <= wob:
                # Lit from the upper left; darker toward the lower rim; a little dither.
                light = (-ax - ay) * 0.5 + (1 - r) * 0.8 + rnd.uniform(-0.25, 0.25)
                index = 0 if r > wob - 0.18 and ay > 0 else min(4, max(1, int(1 + light * 2.2)))
                put(img, x, y, MOSS[index])
    for _ in range(rnd.randint(2, 4)):  # sporophyte tips
        x, y = round(cx + rnd.uniform(-rx * 0.6, rx * 0.6)), round(cy - ry * rnd.uniform(0.2, 0.7))
        put(img, x, y, (176, 150, 84))
    return img


def draw_needles(rnd):
    img = blank()
    cx, cy = 8 + rnd.uniform(-1, 1), 8 + rnd.uniform(-1, 1)
    for _ in range(rnd.randint(9, 15)):
        angle = rnd.uniform(0, math.pi)
        length = rnd.uniform(3.5, 6.5)
        ox, oy = cx + rnd.uniform(-4, 4), cy + rnd.uniform(-3, 3)
        color = rnd.choice(NEEDLE)
        for s in range(int(length * 2)):
            t = s / 2 - length / 2
            put(img, round(ox + math.cos(angle) * t), round(oy + math.sin(angle) * t), color)
    return img


def draw_pebbles(rnd):
    img = blank()
    count = rnd.choice([1, 2, 2, 3])
    spots = [(rnd.uniform(4.5, 11.5), rnd.uniform(5.5, 11)) for _ in range(count)]
    for i, (cx, cy) in enumerate(spots):
        rx, ry = rnd.uniform(1.8, 3.6) if i == 0 else rnd.uniform(1.4, 2.6), 0
        ry = rx * rnd.uniform(0.65, 0.85)
        tint = rnd.uniform(-8, 8)
        stone = [tuple(max(0, min(255, int(c + tint))) for c in s) for s in STONE]
        for y in range(SIZE):
            for x in range(SIZE):
                ax, ay = (x + 0.5 - cx) / rx, (y + 0.5 - cy) / ry
                r = math.hypot(ax, ay)
                if r <= 1.0:
                    light = -ax * 0.5 - ay * 0.8
                    index = 0 if r > 0.82 and ay > 0.1 else (3 if light > 0.55 else (2 if light > -0.1 else 1))
                    put(img, x, y, stone[index])
        # a one-pixel contact shadow under each stone
        for x in range(int(cx - rx + 1), int(cx + rx)):
            y = int(cy + ry + 0.5)
            if 0 <= x < SIZE and 0 <= y < SIZE and img.getpixel((x, y))[3] == 0:
                put(img, x, y, (30, 36, 24))
    return img


KINDS = {"leaves": draw_leaves, "moss": draw_moss, "needles": draw_needles, "pebbles": draw_pebbles}


def main():
    out = Path(sys.argv[1])
    variants = int(sys.argv[2]) if len(sys.argv) > 2 else 8
    for kind, draw in KINDS.items():
        (out / kind).mkdir(parents=True, exist_ok=True)
        for n in range(variants):
            rnd = random.Random(f"{kind}-{n}")
            draw(rnd).save(out / kind / f"{n + 1:02d}.png")
    print("wrote", variants, "variants of", ", ".join(KINDS), "to", out)


if __name__ == "__main__":
    main()
