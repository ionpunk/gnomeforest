"""Draw Moss's directional pixel frames with a shared body and opposed foot poses."""

import argparse
from pathlib import Path

from PIL import Image, ImageDraw, ImageOps


ROOT = Path(__file__).resolve().parents[1]
FRAME = 32
EDGE = "#293b30"
SHADOW = "#3c5c42"
GREEN = "#64894e"
FACE = "#83a660"
LIGHT = "#a7bd75"
THROAT = "#d0d99c"
THROAT_SHADE = "#a5b578"
IRIS = "#dfbd72"
PUPIL = "#42362b"
GLINT = "#f4e7ab"


def foot(draw: ImageDraw.ImageDraw, x: int, y: int, turned: bool = False) -> None:
    direction = -1 if turned else 1
    points = ((-2, -3), (1, -3), (3, -1), (3, 1), (1, 1), (0, 0), (-1, 1), (-3, 1), (-3, -1))
    draw.polygon([(x + dx * direction, y + dy) for dx, dy in points], fill=GREEN, outline=EDGE)
    draw.line((x - 1, y - 1, x + 1, y - 1), fill=LIGHT)


def eye(draw: ImageDraw.ImageDraw, x: int, y: int) -> None:
    draw.ellipse((x - 3, y - 3, x + 3, y + 3), fill=GREEN, outline=EDGE)
    draw.ellipse((x - 2, y - 2, x + 2, y + 2), fill=IRIS)
    draw.line((x - 1, y, x + 1, y), fill=PUPIL, width=2)
    draw.point((x - 1, y - 1), fill=GLINT)


def front(draw: ImageDraw.ImageDraw, stride: int) -> None:
    lift = abs(stride)
    draw.polygon([(4, 25), (5, 21), (9, 17), (22, 17), (26, 21), (27, 25), (24, 27), (7, 27)], fill=SHADOW, outline=EDGE)
    for direction in (-1, 1):
        x = 16 + direction * 9
        draw.line((x - 2, 23, x + 2, 22), fill=GREEN, width=2)
        foot(draw, x + direction, 26 - max(0, stride * direction), direction < 0)
    draw.ellipse((8, 14, 23, 26 - lift), fill=THROAT_SHADE, outline=EDGE)
    draw.polygon([(7, 14-lift), (8, 10-lift), (12, 8-lift), (20, 8-lift), (24, 10-lift),
                  (25, 14-lift), (25, 18-lift), (22, 21-lift), (18, 22-lift), (12, 22-lift),
                  (8, 20-lift), (6, 17-lift)], fill=FACE, outline=EDGE)
    draw.polygon([(7, 17-lift), (12, 18-lift), (20, 18-lift), (24, 17-lift), (23, 20-lift),
                  (19, 22-lift), (13, 22-lift), (9, 20-lift)], fill=THROAT)
    draw.line([(7, 16-lift), (11, 18-lift), (20, 18-lift), (24, 16-lift)], fill=SHADOW)
    draw.line((13, 12-lift, 18, 12-lift), fill=LIGHT)
    draw.point((13, 15-lift), fill=SHADOW)
    draw.point((18, 15-lift), fill=SHADOW)
    eye(draw, 10, 10-lift)
    eye(draw, 21, 10-lift)
    foot(draw, 11 + stride, 26 + max(0, -stride))
    foot(draw, 20 + stride, 26 + max(0, stride), True)


def profile(draw: ImageDraw.ImageDraw, stride: int) -> None:
    lift = abs(stride)
    foot(draw, 16 - stride, 25)
    foot(draw, 23 + stride, 26 - lift)
    draw.polygon([(4, 21), (7, 16-lift), (11, 13-lift), (16, 13-lift), (19, 10-lift), (23, 10-lift),
                  (26, 13-lift), (28, 16-lift), (27, 19-lift), (24, 22-lift), (19, 24), (13, 26),
                  (7, 26), (4, 24)], fill=GREEN, outline=EDGE)
    draw.polygon([(17, 19-lift), (23, 18-lift), (27, 17-lift), (25, 21-lift), (21, 23-lift), (15, 24)], fill=THROAT)
    draw.polygon([(9, 16-lift), (14, 14-lift), (17, 15-lift), (13, 16-lift), (9, 19-lift)], fill=LIGHT)
    draw.line([(19, 18-lift), (23, 18-lift), (27, 16-lift)], fill=SHADOW)
    draw.point((26, 15-lift), fill=SHADOW)
    draw.polygon([(5, 22), (8, 18-lift), (12, 18-lift), (15, 21), (14, 25), (9, 26), (5, 25)], fill=SHADOW, outline=EDGE)
    draw.line([(7, 21), (9, 20), (12, 20)], fill=FACE)
    draw.point((10, 22), fill=GREEN)
    eye(draw, 21, 11-lift)
    foot(draw, 9 - stride, 26 + max(0, -stride), True)
    foot(draw, 22 + stride, 26 + max(0, stride))


def back(draw: ImageDraw.ImageDraw, stride: int) -> None:
    lift = abs(stride)
    draw.polygon([(4, 24), (6, 20), (9, 17), (22, 17), (25, 20), (27, 24), (25, 27), (6, 27)], fill=SHADOW, outline=EDGE)
    draw.ellipse((7, 8-lift, 13, 16-lift), fill=GREEN, outline=EDGE)
    draw.ellipse((18, 8-lift, 24, 16-lift), fill=GREEN, outline=EDGE)
    draw.polygon([(8, 13-lift), (12, 10-lift), (19, 10-lift), (23, 13-lift), (24, 18-lift), (22, 23),
                  (18, 26), (12, 26), (8, 23), (6, 18-lift)], fill=GREEN, outline=EDGE)
    draw.polygon([(10, 14-lift), (14, 12-lift), (18, 12-lift), (21, 14-lift), (20, 18-lift), (16, 21-lift),
                  (11, 20-lift), (9, 17-lift)], fill=FACE)
    draw.line([(10, 16-lift), (12, 14-lift), (17, 14-lift)], fill=LIGHT)
    for x, y in [(12, 18), (17, 17), (19, 20), (14, 23)]:
        draw.line((x, y-lift, x + 1, y-lift), fill=SHADOW)
    draw.point((8, 11-lift), fill=IRIS)
    draw.point((23, 11-lift), fill=IRIS)
    for direction in (-1, 1):
        x = 16 + direction * 9
        draw.line((x - 1, 23, x + 1, 22), fill=GREEN, width=2)
        foot(draw, x + direction, 26 + max(0, stride * direction), direction < 0)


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
    sheet.save(ROOT / "art" / "frog.png")
    if args.preview_dir:
        args.preview_dir.mkdir(parents=True, exist_ok=True)
        preview = Image.new("RGBA", sheet.size, "#435642")
        preview.alpha_composite(sheet)
        for scale in (1, 4):
            preview.resize((sheet.width * scale, sheet.height * scale), Image.Resampling.NEAREST).save(
                args.preview_dir / f"moss-poses-{scale}x.png"
            )


if __name__ == "__main__":
    main()
