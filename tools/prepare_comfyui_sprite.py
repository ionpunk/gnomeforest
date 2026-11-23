"""Fit one selected ComfyUI subject onto an exact transparent sprite canvas."""

import argparse
from pathlib import Path

from PIL import Image


def prepare(source, size, crop, key, tolerance, colors):
    if crop:
        left, top, right, bottom = crop
        if not (0 <= left < right <= source.width and 0 <= top < bottom <= source.height):
            raise ValueError("Crop must be a nonempty rectangle inside the source")
        source = source.crop(crop)
    if key:
        source.putdata([
            (0, 0, 0, 0) if max(abs(value - sample) for value, sample in zip(pixel, key)) <= tolerance else pixel
            for pixel in source.getdata()
        ])
    alpha = source.getchannel("A")
    bounds = alpha.getbbox()
    if not bounds or alpha.getextrema()[0] == 255:
        raise ValueError("Expected a subject with a transparent background; check the crop, color key or matte")
    subject = source.crop(bounds)
    subject.thumbnail((size[0] - 2, size[1] - 2), Image.Resampling.BOX)

    # Quantize only foreground pixels, with a hard alpha edge and no dithering.
    pixels = list(subject.getdata())
    opaque = [pixel[:3] for pixel in pixels if pixel[3] >= 128]
    if not opaque:
        raise ValueError("Subject disappeared at the final size")
    strip = Image.new("RGB", (len(opaque), 1))
    strip.putdata(opaque)
    reduced = iter(strip.quantize(colors=colors, dither=Image.Dither.NONE).convert("RGB").getdata())
    subject.putdata([(*next(reduced), 255) if pixel[3] >= 128 else (0, 0, 0, 0) for pixel in pixels])

    canvas = Image.new("RGBA", size)
    canvas.paste(subject, ((size[0] - subject.width) // 2, (size[1] - subject.height) // 2))
    return canvas


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--size", type=int, nargs=2, metavar=("WIDTH", "HEIGHT"), required=True)
    parser.add_argument("--crop", type=int, nargs=4, metavar=("LEFT", "TOP", "RIGHT", "BOTTOM"))
    parser.add_argument("--key", type=int, nargs=3, metavar=("RED", "GREEN", "BLUE"))
    parser.add_argument("--tolerance", type=int, choices=range(256), default=24, metavar="0-255")
    parser.add_argument("--colors", type=int, choices=range(2, 257), default=24, metavar="2-256")
    args = parser.parse_args()
    if any(dimension < 16 or dimension % 16 for dimension in args.size):
        parser.error("Final dimensions must be positive multiples of 16")
    if args.key and any(channel < 0 or channel > 255 for channel in args.key):
        parser.error("Background key channels must be in 0–255")
    if args.output.suffix.lower() != ".png":
        parser.error("Use a .png output for transparency")
    if args.output.exists():
        parser.error("Use a new output path to keep raw sources and previous candidates intact")
    with Image.open(args.source) as source:
        canvas = prepare(source.convert("RGBA"), tuple(args.size), args.crop, args.key, args.tolerance, args.colors)
    args.output.parent.mkdir(parents=True, exist_ok=True)
    canvas.save(args.output)
    print(f"Saved {canvas.width}x{canvas.height} {args.output}")


if __name__ == "__main__":
    main()
