"""Assert atlas outline invariants and build native/4x in-game ground comparisons."""

import argparse
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont


ROOT = Path(__file__).resolve().parents[1]
ATLAS_SIZE = (480, 224)
PROP_ROW_Y = 192
PROP_SLOTS = 15
FRAME_SIZE = 32
SAMPLES = [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14]
BG_TILES = [(0, 0), (4, 0), (8, 0)]
NEIGHBORS = [(dx, dy) for dy in (-1, 0, 1) for dx in (-1, 0, 1) if dx or dy]


def luminance(rgb):
    return 0.30 * rgb[0] + 0.59 * rgb[1] + 0.11 * rgb[2]


def assert_invariants(original: Image.Image, updated: Image.Image) -> list[int]:
    if original.size != ATLAS_SIZE or updated.size != ATLAS_SIZE:
        raise AssertionError(f"Expected both atlases to be {ATLAS_SIZE}")
    if original.getchannel("A") != updated.getchannel("A"):
        raise AssertionError("Outline recoloring changed the alpha mask")
    if original.crop((0, 0, ATLAS_SIZE[0], PROP_ROW_Y)).tobytes() != updated.crop(
        (0, 0, ATLAS_SIZE[0], PROP_ROW_Y)
    ).tobytes():
        raise AssertionError("Tree and snag slots changed; this pass only owns prop outlines")
    old_pixels = original.load()
    new_pixels = updated.load()
    changed_counts = [0] * PROP_SLOTS
    for y in range(PROP_ROW_Y, PROP_ROW_Y + FRAME_SIZE):
        for x in range(ATLAS_SIZE[0]):
            if old_pixels[x, y] == new_pixels[x, y]:
                continue
            slot = x // FRAME_SIZE
            if slot >= PROP_SLOTS:
                raise AssertionError(f"Unexpected changed pixel outside prop slots at {(x, y)}")
            local_x = x % FRAME_SIZE
            local_y = y - PROP_ROW_Y
            red, green, blue, alpha = old_pixels[x, y]
            if alpha == 0 or luminance((red, green, blue)) > 58:
                raise AssertionError(f"A non-outline source pixel changed at {(x, y)}")
            touches_transparency = False
            for dx, dy in NEIGHBORS:
                nx, ny = local_x + dx, local_y + dy
                if nx < 0 or ny < 0 or nx >= FRAME_SIZE or ny >= FRAME_SIZE:
                    touches_transparency = True
                    break
                if old_pixels[slot * FRAME_SIZE + nx, PROP_ROW_Y + ny][3] < 255:
                    touches_transparency = True
                    break
            if not touches_transparency:
                raise AssertionError(f"An interior dark detail changed at {(x, y)}")
            changed_counts[slot] += 1
    if not all(count > 0 for count in changed_counts):
        empty = [index for index, count in enumerate(changed_counts) if count == 0]
        raise AssertionError(f"No contour pixels changed in prop slots {empty}")
    return changed_counts


def _ground_sample(terrain: Image.Image, tile: tuple[int, int]) -> Image.Image:
    x, y = tile
    patch = terrain.crop((x * 32, y * 32, (x + 1) * 32, (y + 1) * 32))
    background = Image.new("RGBA", (96, 96))
    for row in range(3):
        for column in range(3):
            background.alpha_composite(patch, (column * 32, row * 32))
    return background


def build_comparison(original: Image.Image, updated: Image.Image, out_dir: Path) -> None:
    terrain = Image.open(ROOT / "art" / "glade_terrain.png").convert("RGBA")
    font = ImageFont.load_default()
    label_height = 14
    row_height = 96 + label_height
    pair_width = 96 * 2 + 8
    preview = Image.new("RGBA", (pair_width, row_height * len(SAMPLES)), (24, 31, 27, 255))
    draw = ImageDraw.Draw(preview)
    for row, slot in enumerate(SAMPLES):
        top = row * row_height
        bg = _ground_sample(terrain, BG_TILES[row % len(BG_TILES)])
        original_sprite = original.crop((slot * 32, PROP_ROW_Y, (slot + 1) * 32, PROP_ROW_Y + 32))
        updated_sprite = updated.crop((slot * 32, PROP_ROW_Y, (slot + 1) * 32, PROP_ROW_Y + 32))
        original_view = bg.copy()
        updated_view = bg.copy()
        original_view.alpha_composite(original_sprite, (32, 32))
        updated_view.alpha_composite(updated_sprite, (32, 32))
        draw.text((0, top), f"slot {slot:02d} original", fill=(232, 226, 199, 255), font=font)
        draw.text((100, top), f"slot {slot:02d} selective", fill=(232, 226, 199, 255), font=font)
        preview.alpha_composite(original_view, (0, top + label_height))
        preview.alpha_composite(updated_view, (100, top + label_height))
    out_dir.mkdir(parents=True, exist_ok=True)
    preview.save(out_dir / "prop-outlines-native.png")
    preview.resize((preview.width * 4, preview.height * 4), Image.Resampling.NEAREST).save(
        out_dir / "prop-outlines-4x.png"
    )


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("original", type=Path, help="Atlas packed before selective outlines")
    parser.add_argument("updated", type=Path, help="Atlas packed with selective outlines")
    parser.add_argument("--out-dir", type=Path, default=ROOT / ".development" / "prop-outline-review")
    args = parser.parse_args()
    original = Image.open(args.original).convert("RGBA")
    updated = Image.open(args.updated).convert("RGBA")
    counts = assert_invariants(original, updated)
    build_comparison(original, updated, args.out_dir)
    print(f"PASS outline pixels changed by slot: {counts}")
    print(f"Wrote native and 4x comparisons to {args.out_dir}")


if __name__ == "__main__":
    main()
