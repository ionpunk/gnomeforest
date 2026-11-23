"""Draw Sable's hand-authored, four-direction resident sprite sheet."""

import argparse
from pathlib import Path

from PIL import Image, ImageDraw, ImageOps


ROOT = Path(__file__).resolve().parents[1]
FRAME = 32
EDGE = "#293b30"
SHADOW = "#624d3d"
BODY = "#9a7454"
BODY_LIGHT = "#ba9468"
BODY_DARK = "#76543f"
FACE = "#e6d5ad"
FACE_SHADE = "#c9b78e"
EYE = "#d49d49"
PUPIL = "#342b27"
BEAK = "#d9a04c"
FOOT = "#c07c42"


def eye(draw: ImageDraw.ImageDraw, x: int, y: int) -> None:
    draw.ellipse((x - 4, y - 4, x + 4, y + 4), fill=EDGE)
    draw.ellipse((x - 3, y - 3, x + 3, y + 3), fill=EYE)
    draw.ellipse((x - 1, y - 2, x + 1, y + 2), fill=PUPIL)
    draw.point((x - 1, y - 2), fill="#f1d68a")


def talon(draw: ImageDraw.ImageDraw, x: int, y: int, lifted: bool = False) -> None:
    if lifted:
        draw.line((x, y, x + 1, y + 1), fill=FOOT, width=2)
        draw.line((x + 1, y + 1, x - 1, y + 2), fill=FOOT)
        draw.point((x + 3, y + 1), fill=FOOT)
    else:
        draw.line((x - 2, y - 1, x + 2, y - 1), fill=FOOT, width=2)
        draw.line((x, y - 1, x - 1, y + 2), fill=FOOT)
        draw.line((x + 1, y - 1, x + 2, y + 2), fill=FOOT)


def front(draw: ImageDraw.ImageDraw, stride: int) -> None:
    draw.ellipse((5, 12, 26, 27), fill=BODY_DARK, outline=EDGE)
    draw.polygon([(6, 15), (8, 7), (12, 3), (15, 8), (18, 3), (24, 7),
                  (27, 15), (26, 21), (22, 26), (10, 26), (6, 21)], fill=BODY, outline=EDGE)
    draw.polygon([(8, 15), (10, 10), (15, 8), (16, 10), (17, 8), (22, 10),
                  (25, 15), (24, 21), (20, 24), (12, 24), (9, 21)], fill=FACE_SHADE, outline=EDGE)
    draw.ellipse((9, 10, 22, 23), fill=FACE, outline=EDGE)
    eye(draw, 12, 15)
    eye(draw, 20, 15)
    draw.polygon([(14, 19), (18, 19), (16, 22)], fill=BEAK, outline=EDGE)
    draw.line((8, 10, 10, 7), fill=BODY_LIGHT)
    draw.line((20, 7, 23, 10), fill=BODY_LIGHT)
    draw.polygon([(8, 19), (12, 21), (14, 25), (10, 24)], fill=BODY_LIGHT)
    draw.polygon([(24, 19), (20, 21), (18, 25), (22, 24)], fill=BODY_LIGHT)
    talon(draw, 12, 27, stride > 0)
    talon(draw, 21, 27, stride < 0)


def profile(draw: ImageDraw.ImageDraw, stride: int) -> None:
    draw.ellipse((5, 13, 26, 27), fill=BODY_DARK, outline=EDGE)
    draw.polygon([(5, 17), (7, 9), (13, 5), (17, 7), (21, 5), (26, 9),
                  (28, 14), (27, 20), (22, 25), (12, 26), (7, 23)], fill=BODY, outline=EDGE)
    draw.polygon([(10, 15), (12, 10), (18, 9), (23, 12), (25, 16), (23, 21),
                  (18, 24), (12, 23), (10, 20)], fill=FACE, outline=EDGE)
    eye(draw, 18, 15)
    draw.polygon([(23, 16), (29, 18), (23, 20)], fill=BEAK, outline=EDGE)
    draw.line((12, 13, 14, 10), fill=FACE_SHADE)
    draw.polygon([(8, 19), (11, 20), (16, 24), (12, 24)], fill=BODY_LIGHT)
    draw.polygon([(17, 10), (20, 7), (23, 10)], fill=BODY_LIGHT)
    talon(draw, 12 - stride, 27, stride < 0)
    talon(draw, 21 + stride, 27, stride > 0)


def back(draw: ImageDraw.ImageDraw, stride: int) -> None:
    draw.ellipse((5, 12, 26, 27), fill=BODY_DARK, outline=EDGE)
    draw.polygon([(6, 15), (8, 7), (12, 3), (16, 8), (20, 3), (24, 7),
                  (27, 15), (26, 21), (22, 26), (10, 26), (6, 21)], fill=BODY, outline=EDGE)
    draw.polygon([(8, 16), (11, 11), (16, 9), (21, 11), (24, 16),
                  (22, 21), (16, 24), (10, 21)], fill=BODY_LIGHT)
    for x, y in ((11, 15), (16, 13), (21, 16), (13, 19), (19, 20)):
        draw.point((x, y), fill=BODY_DARK)
    draw.line((10, 10, 12, 7), fill=FACE_SHADE)
    draw.line((20, 7, 22, 10), fill=FACE_SHADE)
    talon(draw, 12, 27, stride > 0)
    talon(draw, 21, 27, stride < 0)


def draw_frame(direction: str, stride: int) -> Image.Image:
    image = Image.new("RGBA", (FRAME, FRAME))
    draw = ImageDraw.Draw(image)
    if direction == "down":
        front(draw, stride)
    elif direction == "up":
        back(draw, stride)
    else:
        profile(draw, stride)
        if direction == "left":
            image = ImageOps.mirror(image)
    return image


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--preview-dir", type=Path)
    args = parser.parse_args()
    sheet = Image.new("RGBA", (FRAME * 3, FRAME * 4))
    for row, direction in enumerate(("down", "left", "right", "up")):
        for column, stride in enumerate((-1, 0, 1)):
            sheet.alpha_composite(draw_frame(direction, stride), (column * FRAME, row * FRAME))
    sheet.save(ROOT / "art" / "owl.png")
    if args.preview_dir:
        args.preview_dir.mkdir(parents=True, exist_ok=True)
        preview = Image.new("RGBA", sheet.size, "#435642")
        preview.alpha_composite(sheet)
        for scale in (1, 4):
            preview.resize((sheet.width * scale, sheet.height * scale), Image.Resampling.NEAREST).save(
                args.preview_dir / f"owl-poses-{scale}x.png"
            )


if __name__ == "__main__":
    main()
