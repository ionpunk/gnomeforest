"""Add restrained cool-evergreen highlights to the spruce atlas slot.

The 96x96 spruce slot is a 3x enlargement of a 32px sprite. The pass lifts a
few opaque canopy pixels into an existing spruce highlight color, while keeping
the alpha mask, contact shadow, slot, and all other atlas pixels unchanged.
"""

from pathlib import Path

from PIL import Image


ATLAS = Path(__file__).resolve().parents[1] / "art" / "forest_props.png"
SPRUCE_ORIGIN = (384, 0)
SLOT_SIZE = 96
CANOPY_LIGHT = (109, 122, 80)
FOLIAGE_COLORS = {
    (42, 56, 40),
    (47, 63, 43),
    (52, 69, 46),
    (57, 76, 49),
    (77, 87, 57),
    (95, 100, 66),
}

# 3x3 native-pixel clusters along the upper-left-lit crown and branch tiers.
CLUSTERS = [(39, 15), (24, 39), (60, 42), (66, 54)]


def main() -> None:
    atlas = Image.open(ATLAS).convert("RGBA")
    if atlas.size != (480, 224):
        raise ValueError(f"Unexpected forest atlas dimensions: {atlas.size}")
    before = atlas.copy()
    pixels = atlas.load()
    origin_x, origin_y = SPRUCE_ORIGIN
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
        raise AssertionError("Spruce refinement did not match any opaque foliage pixels")
    if atlas.getchannel("A").tobytes() != before.getchannel("A").tobytes():
        raise AssertionError("Spruce refinement changed an alpha or shadow mask")
    for y in range(atlas.height):
        for x in range(atlas.width):
            if not (origin_x <= x < origin_x + SLOT_SIZE and origin_y <= y < origin_y + SLOT_SIZE):
                if pixels[x, y] != before.getpixel((x, y)):
                    raise AssertionError("Spruce refinement changed pixels outside its atlas slot")

    atlas.save(ATLAS)


if __name__ == "__main__":
    main()
