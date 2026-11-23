"""Draw Ripple's original 32-pixel pond fish swim poses."""

import argparse
from pathlib import Path

from PIL import Image, ImageDraw, ImageOps


ROOT = Path(__file__).resolve().parents[1]
FRAME = 32
OUTLINE = "#383d3c"
FIN_SHADE = "#985d47"
FIN_LIGHT = "#c28a60"
BACK = "#ac614d"
SCALES = "#d99566"
GILL = "#af7158"
BELLY = "#f0c890"
GLINT = "#f9e6ad"


def side_pose(stride: int) -> Image.Image:
    fish = Image.new("RGBA", (FRAME, FRAME))
    ink = ImageDraw.Draw(fish)
    tail = stride * 2
    ink.polygon(
        [(10, 15), (7, 14 + tail), (4, 11 + tail), (4, 15 + tail),
         (5, 17 + tail), (4, 21 + tail), (7, 19 + tail), (11, 17)],
        fill=FIN_SHADE, outline=OUTLINE,
    )
    ink.line([(5, 14 + tail), (7, 16 + tail), (9, 16)], fill=FIN_LIGHT)
    ink.polygon([(13, 12), (14, 10), (18, 9), (17, 12)], fill=FIN_LIGHT, outline=OUTLINE)
    ink.polygon(
        [(8, 15), (11, 13), (15, 12), (20, 12), (24, 13), (26, 15), (26, 17),
         (24, 19), (20, 20), (15, 20), (11, 19), (8, 17)],
        fill=SCALES, outline=OUTLINE,
    )
    ink.line([(11, 15), (15, 13), (20, 13), (23, 14)], fill=BACK)
    ink.line([(11, 17), (15, 18), (20, 19), (24, 18)], fill=BELLY)
    ink.line([(14, 16), (17, 16), (19, 15)], fill=BELLY)
    ink.line([(20, 15), (19, 16), (20, 17)], fill=GILL)
    ink.point((23, 15), fill=OUTLINE)
    ink.point((22, 14), fill=GLINT)
    ink.point((25, 17), fill=GILL)
    ink.polygon(
        [(16, 17), (17, 18), (15, 21 + abs(stride)), (13, 21 + abs(stride)), (14, 18)],
        fill=FIN_LIGHT, outline=BACK,
    )
    return fish


def overhead_pose(stride: int) -> Image.Image:
    fish = Image.new("RGBA", (FRAME, FRAME))
    ink = ImageDraw.Draw(fish)
    tail_sway = stride

    ink.polygon(
        [(14, 21), (11 + tail_sway, 25), (8 + tail_sway, 29), (14, 27),
         (16, 30), (18, 27), (24 + tail_sway, 29), (21 + tail_sway, 25), (18, 21)],
        fill=FIN_SHADE, outline=OUTLINE,
    )
    ink.line([(11 + tail_sway, 25), (14, 26)], fill=FIN_LIGHT)
    ink.line([(21 + tail_sway, 25), (18, 26)], fill=FIN_LIGHT)
    ink.polygon([(10, 12), (6, 10), (7, 15), (11, 18)], fill=FIN_SHADE, outline=OUTLINE)
    ink.polygon([(22, 12), (26, 10), (25, 15), (21, 18)], fill=FIN_SHADE, outline=OUTLINE)
    ink.line([(7, 12), (9, 15)], fill=FIN_LIGHT)
    ink.line([(25, 12), (23, 15)], fill=FIN_LIGHT)
    ink.polygon(
        [(16, 5), (13, 6), (11, 8), (9, 11), (8, 14), (9, 18), (11, 21),
         (14, 24), (18, 24), (21, 21), (23, 18), (24, 14), (23, 11),
         (21, 8), (19, 6)],
        fill=SCALES, outline=OUTLINE,
    )
    ink.polygon(
        [(16, 7), (14, 9), (13, 12), (13, 15), (14, 18), (16, 20),
         (18, 18), (19, 15), (19, 12), (18, 9)],
        fill=BACK,
    )
    ink.polygon([(16, 11), (14, 13), (15, 17), (16, 19), (17, 17), (18, 13)],
                fill=FIN_LIGHT, outline=FIN_SHADE)
    ink.line([(10, 16), (12, 18), (14, 19)], fill=BELLY)
    ink.line([(22, 16), (20, 18), (18, 19)], fill=BELLY)
    ink.line([(11, 12), (13, 13)], fill=GILL)
    ink.line([(21, 12), (19, 13)], fill=GILL)
    ink.point((13, 8), fill=OUTLINE)
    ink.point((19, 8), fill=OUTLINE)
    ink.point((13, 9), fill=GLINT)
    ink.point((19, 9), fill=GLINT)
    return fish


def compress_overhead(pose: Image.Image) -> Image.Image:
    width = 26
    compressed = pose.resize((width, FRAME), Image.Resampling.NEAREST)
    frame = Image.new("RGBA", (FRAME, FRAME))
    frame.paste(compressed, ((FRAME - width) // 2, 0))
    return frame


def build_sheet() -> Image.Image:
    sheet = Image.new("RGBA", (FRAME * 3, FRAME * 4))
    for column, stride in enumerate((-1, 0, 1)):
        right = side_pose(stride)
        up = compress_overhead(overhead_pose(stride))
        directions = (ImageOps.flip(up), ImageOps.mirror(right), right, up)
        for row, pose in enumerate(directions):
            sheet.paste(pose, (column * FRAME, row * FRAME))
    return sheet


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--out", type=Path, default=ROOT / "art" / "fish.png")
    args = parser.parse_args()
    build_sheet().save(args.out, optimize=True)


if __name__ == "__main__":
    main()
