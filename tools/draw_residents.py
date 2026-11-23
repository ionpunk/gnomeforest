"""Draw original 32×32 resident frames for The Wild Deep."""
from pathlib import Path

from PIL import Image, ImageDraw, ImageOps

ROOT = Path(__file__).resolve().parents[1]
INK = "#202322"


def frame():
    image = Image.new("RGBA", (32, 32))
    return image, ImageDraw.Draw(image)


def gnome(direction, stride):
    image, draw = frame()
    lift = abs(stride)
    hat = [(6, 16), (8, 12), (11, 10), (13, 6), (16, 3), (21, 2), (22, 4),
           (19, 6), (21, 8), (22, 11), (25, 14), (26, 17), (22, 18), (10, 18)]

    def shifted(points):
        return [(x, y - lift) for x, y in points]

    for x, y in [(10, 27 + stride), (18, 27 - stride)]:
        draw.rounded_rectangle((x, y, x + 4, min(30, y + 3)), 1, fill="#3e3731", outline=INK)
    draw.polygon(shifted([(11, 18), (21, 18), (24, 26), (21, 29), (11, 29), (8, 26)]),
                 fill="#438378", outline=INK)
    draw.polygon(shifted([(15, 24), (20, 21), (23, 26), (21, 28), (15, 28)]), fill="#315f59")
    if direction == "up":
        draw.rectangle((11, 20 - lift, 20, 24 - lift), fill="#a86b44", outline=INK)
        draw.line((12, 20 - lift, 19, 20 - lift), fill="#daa577")
        draw.line((16, 20 - lift, 16, 24 - lift), fill="#72513b")
    else:
        profile = direction == "right"
        face_x = 21 if profile else 18
        draw.rectangle((10, 14 - lift, 22, 21 - lift), fill="#d99c71", outline=INK)
        draw.polygon(shifted([(10, 18), (15, 18), (17, 20), (face_x + 1, 18), (24, 20),
                              (21, 22), (19, 25), (16, 27), (12, 24), (9, 22)]),
                     fill="#efe1b9", outline=INK)
        draw.polygon(shifted([(20, 21), (21, 22), (18, 25), (16, 26), (14, 24)]), fill="#c5b792")
        draw.rectangle((face_x, 17 - lift, face_x + 2, 19 - lift), fill="#e9ae7e")
        draw.point((face_x - 1, 17 - lift), fill=INK)
        if not profile:
            draw.point((13, 17 - lift), fill=INK)
        draw.point((10, 25 - lift), fill="#d99c71")
    draw.polygon(shifted(hat), fill="#cf8a35", outline=INK)
    draw.polygon(shifted([(8, 15), (11, 11), (14, 8), (16, 4), (20, 3), (19, 5),
                          (16, 8), (15, 12), (12, 15)]), fill="#efb858")
    draw.polygon(shifted([(10, 16), (17, 14), (21, 11), (24, 14), (25, 16), (21, 17), (12, 17)]),
                 fill="#a26535")
    if direction != "up":
        draw.point((10, 14 - lift), fill="#f5d484")
    return image


def rabbit(direction, stride):
    image, draw = frame()
    lift = abs(stride)
    side = direction == "right"
    x = 20 if side else 16
    draw.ellipse((8, 18 - lift, 23, 28 - lift), fill="#b9b4aa", outline=INK)
    draw.ellipse((8 - stride, 26, 13 - stride, 29), fill="#dcd3c1", outline=INK)
    draw.ellipse((17 + stride, 26, 22 + stride, 29), fill="#dcd3c1", outline=INK)
    if side or direction == "up":
        left = 7 if side else 13
        draw.ellipse((left, 21 - lift, left + 6, 26 - lift), fill="#e4daca", outline=INK)
    draw.rounded_rectangle((x - 5, 5 - lift, x - 1, 18 - lift), 2, fill="#cfc8bc", outline=INK)
    draw.rounded_rectangle((x + 1, 4 - lift, x + 5, 18 - lift), 2, fill="#dcd3c1", outline=INK)
    if direction != "up":
        draw.line((x - 3, 7 - lift, x - 3, 14 - lift), fill="#b88386")
        draw.line((x + 3, 6 - lift, x + 3, 13 - lift), fill="#cc9b9c")
    draw.ellipse((x - 6, 13 - lift, x + 6, 24 - lift), fill="#dcd3c1", outline=INK)
    if direction != "up":
        draw.ellipse((x - 3, 19 - lift, x + 4, 23 - lift), fill="#eee3cc")
        draw.point((x + 3, 18 - lift), fill=INK)
        if not side:
            draw.point((x - 3, 18 - lift), fill=INK)
        draw.point((x + (5 if side else 0), 20 - lift), fill="#91636b")
    return image


def hedgehog(direction, stride):
    image, draw = frame()
    lift = abs(stride)
    side = direction == "right"
    outline = [(4, 22), (5, 18), (4, 15), (8, 16), (9, 12), (12, 14), (15, 10),
               (17, 13), (21, 11), (23, 15), (26, 14), (28, 19), (29, 24), (25, 27),
               (20, 29), (9, 29), (5, 27)]
    for x, offset in [(8, stride), (19, -stride)]:
        draw.rounded_rectangle((x + offset, 26, x + offset + 4, 30), 1, fill="#87604a", outline=INK)
    draw.polygon([(x, y - lift) for x, y in outline], fill="#704a3c", outline=INK)
    for x, y in [(8, 19), (11, 16), (13, 20), (16, 15), (18, 18), (21, 15), (24, 19),
                 (8, 24), (12, 25), (16, 23), (20, 24), (24, 23)]:
        draw.line((x, y - lift, x + 2, y + 1 - lift), fill="#ab7450")
        draw.point((x - 1, y - 1 - lift), fill="#d09560")
    if direction != "up":
        x = 23 if side else 16
        draw.polygon([(x-7, 25-lift), (x-3, 20-lift), (x+2, 20-lift),
                      (x+7, 24-lift), (x+3, 27-lift), (x-5, 27-lift)], fill="#c39b73", outline=INK)
        draw.ellipse((x-5, 17-lift, x-1, 21-lift), fill="#c39b73", outline=INK)
        draw.point((x + 2, 22 - lift), fill=INK)
        if not side:
            draw.point((x - 2, 22 - lift), fill=INK)
        draw.point((x + (6 if side else 0), 24 - lift), fill=INK)
    return image


for filename, draw_frame in [("himp", gnome), ("rabbit", rabbit), ("hedgehog", hedgehog)]:
    sheet = Image.new("RGBA", (96, 128))
    for row, direction in enumerate(("down", "left", "right", "up")):
        for column, stride in enumerate((-1, 0, 1)):
            facing = "right" if direction == "left" else direction
            sprite = draw_frame(facing, stride)
            if direction == "left":
                sprite = ImageOps.mirror(sprite)
            sheet.paste(sprite, (32 * column, 32 * row))
    sheet.save(ROOT / "art" / f"{filename}.png")
