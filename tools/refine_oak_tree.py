"""Add a restrained native-grid canopy highlight to the oak atlas slot.

The 96x96 oak slot is a 3x enlargement of a 32px sprite. This pass lifts a few
existing foliage pixels into the oak's own light olive palette. It preserves
the alpha mask, shadow, atlas layout, and every other family.
"""

from pathlib import Path

from PIL import Image


ATLAS = Path(__file__).resolve().parents[1] / "art" / "forest_props.png"
OAK_ORIGIN = (96, 0)
SLOT_SIZE = 96
CANOPY_LIGHT = (139, 145, 99)
FOLIAGE_COLORS = {
    (40, 56, 40),
    (54, 75, 48),
    (69, 97, 56),
    (93, 119, 69),
}

# 3x3 native-pixel clusters on the upper-left-lit canopy and side boughs.
CLUSTERS = [(42, 18), (18, 30), (24, 39), (60, 24)]


def main() -> None:
    atlas = Image.open(ATLAS).convert("RGBA")
    if atlas.size != (480, 224):
        raise ValueError(f"Unexpected forest atlas dimensions: {atlas.size}")
    before = atlas.copy()
    pixels = atlas.load()
    origin_x, origin_y = OAK_ORIGIN
    palette = FOLIAGE_COLORS | {CANOPY_LIGHT}
    matched_pixels = 0

    for left, top in CLUSTERS:
        for y in range(top, top + 3):
            for x in range(left, left + 3):
                atlas_x, atlas_y = origin_x + x, origin_y + y
                red, green, blue, alpha = pixels[atlas_x, atlas_y]
                if alpha == 255 and (red, green, blue) in palette:
                    pixels[atlas_x, atlas_y] = (*CANOPY_LIGHT, alpha)
                    matched_pixels += 1

    if matched_pixels == 0:
        raise AssertionError("Oak refinement did not match any opaque foliage pixels")
    if atlas.getchannel("A").tobytes() != before.getchannel("A").tobytes():
        raise AssertionError("Oak refinement changed an alpha or shadow mask")
    for y in range(atlas.height):
        for x in range(atlas.width):
            if not (origin_x <= x < origin_x + SLOT_SIZE and origin_y <= y < origin_y + SLOT_SIZE):
                if pixels[x, y] != before.getpixel((x, y)):
                    raise AssertionError("Oak refinement changed pixels outside its atlas slot")

    atlas.save(ATLAS)


if __name__ == "__main__":
    main()
