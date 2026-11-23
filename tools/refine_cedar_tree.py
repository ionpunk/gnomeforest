"""Add a hand-authored, native-pixel foliage pass to the cedar atlas slot.

The tree occupies slot (0, 0) at 3x scale from a 32px source. This pass edits
only RGB inside existing opaque pixels, so the atlas alpha, shadow and footprint
remain unchanged. Running it repeatedly is safe.
"""

from pathlib import Path

from PIL import Image


ATLAS = Path(__file__).resolve().parents[1] / "art" / "forest_props.png"
LIGHT_LEAF = (119, 137, 97)
MID_LEAF = (73, 98, 65)

# Coordinates are 3x3 pixel clusters on the cedar's native 32px grid.
# The warm canopy light comes from the upper left, matching the established art.
CLUSTERS = [
    ((42, 19), LIGHT_LEAF),
    ((36, 25), LIGHT_LEAF),
    ((24, 31), MID_LEAF),
    ((18, 49), LIGHT_LEAF),
    ((24, 55), MID_LEAF),
    ((66, 34), LIGHT_LEAF),
    ((72, 40), MID_LEAF),
    ((60, 46), LIGHT_LEAF),
]


def main() -> None:
    atlas = Image.open(ATLAS).convert("RGBA")
    if atlas.size != (480, 224):
        raise ValueError(f"Unexpected forest atlas dimensions: {atlas.size}")
    pixels = atlas.load()
    before_alpha = atlas.getchannel("A").copy()

    for (left, top), color in CLUSTERS:
        for y in range(top, top + 3):
            for x in range(left, left + 3):
                red, green, blue, alpha = pixels[x, y]
                if alpha:
                    pixels[x, y] = (*color, alpha)

    if atlas.getchannel("A").tobytes() != before_alpha.tobytes():
        raise AssertionError("Cedar refinement changed the atlas alpha mask")
    atlas.save(ATLAS)


if __name__ == "__main__":
    main()
