"""Add native-grid bark highlights to the veteran snag atlas slot.

The 96x96 slot is a 3x enlargement of a 32px sprite. Small highlights follow
the existing trunk and root ridges using only its bark palette. The silhouette,
alpha/shadow mask, placement, and all other atlas pixels remain unchanged.
"""

from pathlib import Path

from PIL import Image


ATLAS = Path(__file__).resolve().parents[1] / "art" / "forest_props.png"
SNAG_ORIGIN = (96, 96)
SLOT_SIZE = 96
BARK_LIGHT = (146, 112, 77)
BARK_COLORS = {
    (69, 54, 43),
    (82, 62, 48),
    (92, 70, 52),
    (102, 77, 56),
    (111, 85, 60),
    (120, 91, 63),
    (130, 99, 68),
    (137, 105, 72),
}

# 3x3 native-pixel flecks along the central trunk and exposed roots.
CLUSTERS = [(42, 30), (45, 48), (60, 60), (72, 69)]


def main() -> None:
    atlas = Image.open(ATLAS).convert("RGBA")
    if atlas.size != (480, 224):
        raise ValueError(f"Unexpected forest atlas dimensions: {atlas.size}")
    before = atlas.copy()
    pixels = atlas.load()
    origin_x, origin_y = SNAG_ORIGIN
    bark_palette = BARK_COLORS | {BARK_LIGHT}
    matched_pixels = 0

    for left, top in CLUSTERS:
        for y in range(top, top + 3):
            for x in range(left, left + 3):
                atlas_x, atlas_y = origin_x + x, origin_y + y
                red, green, blue, alpha = pixels[atlas_x, atlas_y]
                if alpha == 255 and (red, green, blue) in bark_palette:
                    pixels[atlas_x, atlas_y] = (*BARK_LIGHT, alpha)
                    matched_pixels += 1

    if matched_pixels == 0:
        raise AssertionError("Snag refinement did not match any opaque bark pixels")
    if atlas.getchannel("A").tobytes() != before.getchannel("A").tobytes():
        raise AssertionError("Snag refinement changed an alpha or shadow mask")
    for y in range(atlas.height):
        for x in range(atlas.width):
            if not (origin_x <= x < origin_x + SLOT_SIZE and origin_y <= y < origin_y + SLOT_SIZE):
                if pixels[x, y] != before.getpixel((x, y)):
                    raise AssertionError("Snag refinement changed pixels outside its atlas slot")

    atlas.save(ATLAS)


if __name__ == "__main__":
    main()
