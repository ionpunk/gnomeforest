"""Build the Wild Deep's mist, drizzle, and splash pixel atlas."""

from pathlib import Path

from PIL import Image, ImageDraw


ATLAS = Path(__file__).resolve().parents[1] / "art" / "weather.png"
MIST_OUTLINES = (
    ((1, 30), (14, 28), (23, 22), (42, 20), (51, 12), (68, 10), (83, 14), (92, 21),
     (110, 22), (125, 30), (114, 35), (96, 37), (65, 39), (46, 35), (24, 36), (6, 33)),
    ((3, 27), (20, 25), (39, 16), (54, 17), (69, 10), (83, 12), (97, 19), (111, 20),
     (124, 27), (113, 31), (95, 33), (75, 38), (53, 36), (34, 32), (15, 33), (6, 30)),
    ((2, 30), (19, 25), (32, 15), (51, 13), (68, 17), (83, 17), (93, 21), (109, 22),
     (125, 29), (116, 33), (95, 37), (74, 35), (55, 40), (32, 38), (19, 34), (8, 34)),
)
SPLASH_FRAMES = (
    ("...+...", "..+*+..", "...*...", "..+++..", "......."),
    (".......", ".+...+.", "..+*+..", ".++*++.", "......."),
    (".......", ".......", "+.....+", ".+...+.", "..+++.."),
)


def mist_sprite(outline: tuple[tuple[int, int], ...]) -> Image.Image:
    image = Image.new("RGBA", (128, 48))
    for scale_x, scale_y, alpha in ((1, 1, 15), (.89, .79, 24), (.71, .58, 37), (.47, .33, 46)):
        polygon = [
            (round(64 + (x - 64) * scale_x), round(26 + (y - 26) * scale_y))
            for x, y in outline
        ]
        ImageDraw.Draw(image).polygon(polygon, fill=(195, 213, 206, alpha))
    return image


def main() -> None:
    image = Image.new("RGBA", (384, 60))
    for index, outline in enumerate(MIST_OUTLINES):
        image.paste(mist_sprite(outline), (128 * index, 0))

    pixels = ImageDraw.Draw(image)
    # The head is at (0, 56). The tail climbs three pixels right over eight pixels.
    for row, x in enumerate((3, 3, 2, 2, 2, 1, 1, 0, 0)):
        pixels.point((x, 48 + row), fill=(166, 201, 213, 44 + row * 9))

    splash_colors = {"+": (156, 192, 200, 97), "*": (207, 230, 225, 151)}
    for index, frame in enumerate(SPLASH_FRAMES):
        for y, row in enumerate(frame):
            for x, pixel in enumerate(row):
                if pixel in splash_colors:
                    pixels.point((8 + index * 7 + x, 48 + y), fill=splash_colors[pixel])
    image.save(ATLAS)


if __name__ == "__main__":
    main()
