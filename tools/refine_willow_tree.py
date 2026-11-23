"""Add light native-grid leaf accents to the willow atlas slot.

The 96x96 willow slot is a 3x enlargement of a 32px sprite. This pass brings
out a few leaf clusters along the drooping crown, using the existing willow
palette while preserving its silhouette, alpha/shadow mask, and atlas slot.
"""

from pathlib import Path

from PIL import Image


ATLAS = Path(__file__).resolve().parents[1] / "art" / "forest_props.png"
WILLOW_ORIGIN = (288, 0)
SLOT_SIZE = 96
LEAF_LIGHT = (139, 159, 81)
FOLIAGE_COLORS = {
    (51, 55, 40),
    (67, 87, 48),
    (77, 101, 55),
    (96, 114, 61),
    (103, 129, 65),
    (119, 140, 71),
    (162, 180, 98),
}

# 3x3 native-pixel clusters along the crown and descending side branches.
CLUSTERS = [(45, 18), (15, 39), (69, 36), (21, 48)]


def main() -> None:
    atlas = Image.open(ATLAS).convert("RGBA")
    if atlas.size != (480, 224):
        raise ValueError(f"Unexpected forest atlas dimensions: {atlas.size}")
    before = atlas.copy()
    pixels = atlas.load()
    origin_x, origin_y = WILLOW_ORIGIN
    foliage_palette = FOLIAGE_COLORS | {LEAF_LIGHT}
    matched_pixels = 0

    for left, top in CLUSTERS:
        for y in range(top, top + 3):
            for x in range(left, left + 3):
                atlas_x, atlas_y = origin_x + x, origin_y + y
                red, green, blue, alpha = pixels[atlas_x, atlas_y]
                if alpha == 255 and (red, green, blue) in foliage_palette:
                    pixels[atlas_x, atlas_y] = (*LEAF_LIGHT, alpha)
                    matched_pixels += 1

    if matched_pixels == 0:
        raise AssertionError("Willow refinement did not match any opaque foliage pixels")
    if atlas.getchannel("A").tobytes() != before.getchannel("A").tobytes():
        raise AssertionError("Willow refinement changed an alpha or shadow mask")
    for y in range(atlas.height):
        for x in range(atlas.width):
            if not (origin_x <= x < origin_x + SLOT_SIZE and origin_y <= y < origin_y + SLOT_SIZE):
                if pixels[x, y] != before.getpixel((x, y)):
                    raise AssertionError("Willow refinement changed pixels outside its atlas slot")

    atlas.save(ATLAS)


if __name__ == "__main__":
    main()
