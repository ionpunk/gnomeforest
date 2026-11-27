"""Remove a flat background, downsample the full canvas, and drop isolated specks."""

import argparse
from pathlib import Path

from PIL import Image, ImageChops


def remove_isolated_specks(image):
    pixels = image.load()
    width, height = image.size
    seen = set()
    removed = 0
    for y in range(height):
        for x in range(width):
            if pixels[x, y][3] == 0 or (x, y) in seen:
                continue
            component = []
            pending = [(x, y)]
            seen.add((x, y))
            while pending:
                px, py = pending.pop()
                component.append((px, py))
                for ny in range(max(0, py - 1), min(height, py + 2)):
                    for nx in range(max(0, px - 1), min(width, px + 2)):
                        if (nx, ny) not in seen and pixels[nx, ny][3] > 0:
                            seen.add((nx, ny))
                            pending.append((nx, ny))
            if len(component) == 1:
                pixels[x, y] = (0, 0, 0, 0)
                removed += 1
    return removed


def prepare(sprite, size, key, tolerance=20):
    image = sprite.convert("RGBA")
    if size[0] > image.width or size[1] > image.height:
        raise ValueError("Target exceeds the source canvas; generate a larger source")
    if image.width * size[1] != image.height * size[0]:
        raise ValueError("Source and target must have the same aspect ratio; the full image is kept")
    red, green, blue, alpha = image.split()
    masks = [channel.point([255 if abs(value - target) <= tolerance else 0
                            for value in range(256)])
             for channel, target in zip((red, green, blue), key)]
    background = ImageChops.darker(ImageChops.darker(masks[0], masks[1]), masks[2])
    if not background.getbbox():
        raise ValueError("Background key matched no pixels")
    alpha.paste(0, mask=background)
    image.putalpha(alpha)
    if image.size != size:
        image = image.resize(size, Image.Resampling.NEAREST)
    return image, remove_isolated_specks(image)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--size", type=int, nargs=2, metavar=("WIDTH", "HEIGHT"), required=True)
    parser.add_argument("--key", type=int, nargs=3, metavar=("RED", "GREEN", "BLUE"), required=True)
    parser.add_argument("--tolerance", type=int, choices=range(256), default=20, metavar="0-255")
    args = parser.parse_args()
    size = tuple(args.size)
    if min(size) < 1:
        parser.error("Final dimensions must be positive")
    if any(channel < 0 or channel > 255 for channel in args.key):
        parser.error("Background key channels must be in 0–255")
    if args.output.suffix.lower() != ".png" or args.output.exists():
        parser.error("Use a new .png output path")

    with Image.open(args.source) as opened:
        try:
            image, removed = prepare(opened, size, args.key, args.tolerance)
        except ValueError as error:
            parser.error(str(error))
    args.output.parent.mkdir(parents=True, exist_ok=True)
    image.save(args.output)
    print(f"Saved {image.width}x{image.height} {args.output}; removed {removed} isolated pixel(s)")


if __name__ == "__main__":
    main()
