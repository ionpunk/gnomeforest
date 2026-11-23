"""Author the surface worms' native pixel frames and optional contact sheets."""

import argparse
from pathlib import Path

from PIL import Image, ImageDraw


ROOT = Path(__file__).resolve().parents[1]
FRAME_SIZE = (16, 10)
OUTLINE = "#58372f"
BELLY = "#88564a"
SKIN = "#b87562"
LIGHT = "#d79478"
BAND = "#e1aa87"

# One integer center pixel per column. Keeping the head at (3, 5) lets the back bend in place.
WRIGGLE = (
    (5, 5, 4, 3, 3, 4, 5, 6, 6, 5, 5),
    (5, 5, 5, 4, 3, 3, 4, 5, 6, 6, 5),
    (5, 5, 6, 6, 5, 4, 3, 3, 4, 5, 6),
    (5, 5, 6, 6, 6, 5, 4, 3, 3, 4, 5),
    (5, 5, 5, 6, 6, 5, 5, 4, 4, 4, 5),
    (5, 5, 4, 4, 4, 5, 6, 6, 5, 4, 4),
)
BURROW_LENGTHS = (11, 9, 7, 5, 3, 2)


def draw_frame(curve: tuple[int, ...]) -> Image.Image:
    image = Image.new("RGBA", FRAME_SIZE)
    pixels = ImageDraw.Draw(image)
    body = [(x, y) for x, y in enumerate(curve, start=3)]
    for x, y in body:
        for dx, dy in ((0, -1), (0, 1), (-1, 0), (1, 0)):
            pixels.point((x + dx, y + dy), fill=OUTLINE)
    for index, (x, y) in enumerate(body):
        pixels.point((x, y), fill=BAND if index == 2 else SKIN)
        if index < len(body) - 1:
            pixels.point((x, y + 1), fill=BELLY)
        if index in (1, 4, 7) and index + 1 < len(body):
            pixels.point((x, y - 1), fill=LIGHT)
    return image


def save_contact_sheet(frames: list[Image.Image], directory: Path, scale: int) -> None:
    cell_width, cell_height = ((FRAME_SIZE[0] + 8) * scale, (FRAME_SIZE[1] + 8) * scale)
    sheet = Image.new("RGBA", (cell_width * 6, cell_height * 2 + 36), "#25332a")
    draw = ImageDraw.Draw(sheet)
    for row, title in enumerate(("Surface wriggle", "Burrowing")):
        y = row * (cell_height + 18)
        draw.text((3, y + 2), title, fill="#f0dfba")
        for column in range(6):
            x = column * cell_width
            draw.rectangle((x + 1, y + 18, x + cell_width - 2, y + cell_height + 16), fill="#526043")
            frame = frames[row * 6 + column].resize(
                (FRAME_SIZE[0] * scale, FRAME_SIZE[1] * scale), Image.Resampling.NEAREST
            )
            sheet.alpha_composite(frame, (x + 4 * scale, y + 18 + 4 * scale))
    sheet.save(directory / f"surface-worms-{scale}x.png")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--preview-dir", type=Path)
    args = parser.parse_args()
    frames = [draw_frame(curve) for curve in WRIGGLE]
    frames.extend(draw_frame(curve[:length]) for curve, length in zip(WRIGGLE, BURROW_LENGTHS))
    strip = Image.new("RGBA", (FRAME_SIZE[0] * len(frames), FRAME_SIZE[1]))
    for index, frame in enumerate(frames):
        strip.alpha_composite(frame, (index * FRAME_SIZE[0], 0))
    strip.save(ROOT / "art" / "surface_worms.png")
    if args.preview_dir is not None:
        args.preview_dir.mkdir(parents=True, exist_ok=True)
        for scale in (1, 4):
            save_contact_sheet(frames, args.preview_dir, scale)


if __name__ == "__main__":
    main()
