"""Report anchor and silhouette stability for three 32x32 walk frames."""

from __future__ import annotations

import argparse
from pathlib import Path
from typing import Sequence

from PIL import Image


FRAME_SIZE = (32, 32)
SHEET_SIZE = (96, 128)
DIRECTIONS = ("Down", "Left", "Right", "Up")


def load_frame(path: Path) -> Image.Image:
    with Image.open(path) as image:
        if image.size != FRAME_SIZE:
            raise ValueError(f"{path}: expected 32x32, got {image.width}x{image.height}")
        if image.mode != "RGBA":
            raise ValueError(f"{path}: expected native RGBA, got {image.mode}")
        return image.copy()


def frame_metrics(frames: Sequence[Image.Image]) -> list[tuple[tuple[int, int, int, int], int, float]]:
    results = []
    for image in frames:
        alpha = image.getchannel("A")
        bounds = alpha.getbbox()
        if bounds is None or alpha.getextrema() != (0, 255):
            raise ValueError("walk frames need both transparent and opaque pixels")
        left, top, right, bottom = bounds
        results.append((bounds, bottom - 1, (left + right - 1) / 2))
    return results


def mask_iou(first: Image.Image, second: Image.Image) -> float:
    a = first.getchannel("A").tobytes()
    b = second.getchannel("A").tobytes()
    intersection = sum(1 for x, y in zip(a, b) if x and y)
    union = sum(1 for x, y in zip(a, b) if x or y)
    return intersection / union if union else 1.0


def changed_ratio(first: Image.Image, second: Image.Image) -> float:
    channels_a, channels_b = first.tobytes(), second.tobytes()
    pixels_a = zip(channels_a[0::4], channels_a[1::4], channels_a[2::4], channels_a[3::4])
    pixels_b = zip(channels_b[0::4], channels_b[1::4], channels_b[2::4], channels_b[3::4])
    union = changed = 0
    for pa, pb in zip(pixels_a, pixels_b):
        if pa[3] or pb[3]:
            union += 1
            changed += pa != pb
    return changed / union if union else 0.0


def report(label: str, frames: Sequence[Image.Image]) -> None:
    metrics = frame_metrics(frames)
    print(f"{label}:")
    for index, (bounds, footline, center) in enumerate(metrics):
        print(f"  frame {index}: bounds={bounds} footline_y={footline} x_center={center:.1f}")
    feet = [item[1] for item in metrics]
    centers = [item[2] for item in metrics]
    ious = [mask_iou(frames[0], frames[1]), mask_iou(frames[1], frames[2])]
    changes = [changed_ratio(frames[0], frames[1]), changed_ratio(frames[1], frames[2])]
    print(f"  footline_y_spread={max(feet) - min(feet)} px")
    print(f"  x_center_spread={max(centers) - min(centers):.1f} px")
    print(f"  minimum_adjacent_alpha_mask_IoU={min(ious):.3f}")
    print("  adjacent_changed_pixel_ratio=" + ", ".join(f"{value:.3f}" for value in changes))


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("frames", nargs=3, type=Path, metavar="FRAME.png",
                        help="exactly three 32x32 RGBA PNGs, ordered phase 0, 1, 2")
    parser.add_argument("--sheet", type=Path,
                        help="optional existing 96x128 resident sheet to report as baseline")
    parser.add_argument("--direction", choices=DIRECTIONS,
                        help="sheet row to extract (required with --sheet)")
    args = parser.parse_args()
    if (args.sheet is None) != (args.direction is None):
        parser.error("--sheet and --direction must be supplied together")

    try:
        frames = [load_frame(path) for path in args.frames]
        report("Input frames (phase order 0, 1, 2)", frames)
        if args.sheet is not None:
            with Image.open(args.sheet) as sheet:
                if sheet.size != SHEET_SIZE:
                    raise ValueError(f"{args.sheet}: expected 96x128, got {sheet.width}x{sheet.height}")
                if sheet.mode != "RGBA":
                    raise ValueError(f"{args.sheet}: expected native RGBA, got {sheet.mode}")
                row = DIRECTIONS.index(args.direction)
                baseline = [sheet.crop((column * 32, row * 32, (column + 1) * 32, (row + 1) * 32))
                            for column in range(3)]
            report(f"Existing sheet baseline ({args.direction})", baseline)
    except (OSError, ValueError) as error:
        parser.error(str(error))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
