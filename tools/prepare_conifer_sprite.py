"""Prepare a conifer by keying, whole-canvas downsampling, and removing isolated specks."""

import argparse
from pathlib import Path

from PIL import Image


def prepare(source: Image.Image, size: tuple[int, int], key: tuple[int, int, int], tolerance: int) -> tuple[Image.Image, int]:
    if source.width < size[0] or source.height < size[1]:
        raise ValueError("Downsampling only; the source cannot be enlarged")
    if source.width * size[1] != source.height * size[0]:
        raise ValueError("Source and target must have the same aspect ratio")

    image = source.convert("RGBA")
    pixels = []
    for pixel in image.getdata():
        if max(abs(pixel[channel] - key[channel]) for channel in range(3)) <= tolerance:
            pixels.append((0, 0, 0, 0))
        else:
            pixels.append(pixel)
    image.putdata(pixels)
    image = image.resize(size, Image.Resampling.NEAREST)

    alpha = image.getchannel("A")
    opaque = alpha.load()
    specks = []
    for y in range(image.height):
        for x in range(image.width):
            if opaque[x, y] == 0:
                continue
            has_neighbor = any(
                0 <= x + dx < image.width
                and 0 <= y + dy < image.height
                and opaque[x + dx, y + dy] > 0
                for dy in (-1, 0, 1)
                for dx in (-1, 0, 1)
                if dx or dy
            )
            if not has_neighbor:
                specks.append((x, y))

    output = image.load()
    for x, y in specks:
        output[x, y] = (0, 0, 0, 0)
    return image, len(specks)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--size", type=int, nargs=2, metavar=("WIDTH", "HEIGHT"), required=True)
    parser.add_argument("--key", type=int, nargs=3, metavar=("RED", "GREEN", "BLUE"), required=True)
    parser.add_argument("--tolerance", type=int, choices=range(256), default=0)
    args = parser.parse_args()
    if args.output.exists():
        parser.error("Choose a new final path; do not overwrite the raw source or a prior selection")
    if any(value <= 0 for value in args.size):
        parser.error("Target dimensions must be positive")
    if any(not 0 <= value <= 255 for value in args.key):
        parser.error("Key channels must be between 0 and 255")
    with Image.open(args.source) as source:
        prepared, specks = prepare(source, tuple(args.size), tuple(args.key), args.tolerance)
    args.output.parent.mkdir(parents=True, exist_ok=True)
    prepared.save(args.output)
    print(f"Saved {prepared.width}x{prepared.height}; removed {specks} isolated pixel specks: {args.output}")


if __name__ == "__main__":
    main()
