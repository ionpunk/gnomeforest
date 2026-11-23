"""Add a hand-authored native-grid canopy highlight to the birch atlas slot.

The 96x96 birch slot is a 3x enlargement of a 32px sprite. This pass warms a few
existing foliage pixels using the birch's original leaf palette. It leaves the
alpha mask, ground shadow, atlas layout, and all other families untouched.
"""

from pathlib import Path

from PIL import Image


ATLAS = Path(__file__).resolve().parents[1] / "art" / "forest_props.png"
BIRCH_ORIGIN = (0, 96)
BIRCH_SIZE = 96
WARM_LEAF = (186, 167, 96)
FOLIAGE_COLORS = {
    (66, 82, 53),
    (88, 108, 61),
    (101, 124, 74),
    (113, 132, 68),
}

# 3x3 native-pixel clusters, placed on the crown and branch foliage.
CLUSTERS = [(39, 18), (27, 39), (60, 42), (60, 51)]


def main() -> None:
    atlas = Image.open(ATLAS).convert("RGBA")
    if atlas.size != (480, 224):
        raise ValueError(f"Unexpected forest atlas dimensions: {atlas.size}")
    before = atlas.copy()
    pixels = atlas.load()
    origin_x, origin_y = BIRCH_ORIGIN
    matched_pixels = 0

    for left, top in CLUSTERS:
        for y in range(top, top + 3):
            for x in range(left, left + 3):
                atlas_x, atlas_y = origin_x + x, origin_y + y
                red, green, blue, alpha = pixels[atlas_x, atlas_y]
                if alpha == 255 and (red, green, blue) in FOLIAGE_COLORS | {WARM_LEAF}:
                    pixels[atlas_x, atlas_y] = (*WARM_LEAF, alpha)
                    matched_pixels += 1

    if matched_pixels == 0:
        raise AssertionError("Birch refinement did not match any opaque foliage pixels")
    if atlas.getchannel("A").tobytes() != before.getchannel("A").tobytes():
        raise AssertionError("Birch refinement changed an alpha or shadow mask")
    for y in range(atlas.height):
        for x in range(atlas.width):
            if not (origin_x <= x < origin_x + BIRCH_SIZE and origin_y <= y < origin_y + BIRCH_SIZE):
                if pixels[x, y] != before.getpixel((x, y)):
                    raise AssertionError("Birch refinement changed pixels outside its atlas slot")

    atlas.save(ATLAS)


if __name__ == "__main__":
    main()
