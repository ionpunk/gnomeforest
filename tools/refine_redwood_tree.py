"""Add native-grid foliage and bark accents to the redwood atlas slot.

The 96x96 slot is a 3x enlargement of a 32px sprite. Small canopy and trunk
clusters reuse the redwood's existing greens and reds, preserving its silhouette,
alpha/shadow mask, atlas placement, and every other family.
"""

from pathlib import Path

from PIL import Image


ATLAS = Path(__file__).resolve().parents[1] / "art" / "forest_props.png"
REDWOOD_ORIGIN = (192, 0)
SLOT_SIZE = 96
CANOPY_LIGHT = (89, 117, 70)
BARK_LIGHT = (140, 82, 73)
FOLIAGE_COLORS = {
    (42, 60, 42),
    (63, 79, 52),
    (71, 98, 60),
}
BARK_COLORS = {
    (73, 47, 44),
    (78, 58, 50),
    (107, 62, 57),
    (125, 74, 67),
}

# Three 3x3 crown highlights and three bark flecks on the trunk's lit edge.
CANOPY_CLUSTERS = [(27, 21), (18, 24), (66, 30)]
TRUNK_CLUSTERS = [(45, 48), (45, 60), (45, 72)]


def main() -> None:
    atlas = Image.open(ATLAS).convert("RGBA")
    if atlas.size != (480, 224):
        raise ValueError(f"Unexpected forest atlas dimensions: {atlas.size}")
    before = atlas.copy()
    pixels = atlas.load()
    origin_x, origin_y = REDWOOD_ORIGIN
    matched_pixels = 0

    for clusters, source_colors, target_color in (
        (CANOPY_CLUSTERS, FOLIAGE_COLORS | {CANOPY_LIGHT}, CANOPY_LIGHT),
        (TRUNK_CLUSTERS, BARK_COLORS | {BARK_LIGHT}, BARK_LIGHT),
    ):
        for left, top in clusters:
            for y in range(top, top + 3):
                for x in range(left, left + 3):
                    atlas_x, atlas_y = origin_x + x, origin_y + y
                    red, green, blue, alpha = pixels[atlas_x, atlas_y]
                    if alpha == 255 and (red, green, blue) in source_colors:
                        pixels[atlas_x, atlas_y] = (*target_color, alpha)
                        matched_pixels += 1

    if matched_pixels == 0:
        raise AssertionError("Redwood refinement did not match any opaque canopy or trunk pixels")
    if atlas.getchannel("A").tobytes() != before.getchannel("A").tobytes():
        raise AssertionError("Redwood refinement changed an alpha or shadow mask")
    for y in range(atlas.height):
        for x in range(atlas.width):
            if not (origin_x <= x < origin_x + SLOT_SIZE and origin_y <= y < origin_y + SLOT_SIZE):
                if pixels[x, y] != before.getpixel((x, y)):
                    raise AssertionError("Redwood refinement changed pixels outside its atlas slot")

    atlas.save(ATLAS)


if __name__ == "__main__":
    main()
