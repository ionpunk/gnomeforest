"""Pack the GNOME-194 tree and snag sources into their existing atlas slots."""

import argparse
from pathlib import Path

from PIL import Image


ROOT = Path(__file__).resolve().parents[1]
ATLAS = ROOT / "art" / "forest_props.png"
SOURCES = ROOT / "art" / "forest_props_gnome194"
TREE_SLOTS = {
    "cedar": (96, 0),
    "oak": (0, 0),
    "redwood": (0, 96),
    "willow": (192, 0),
    "spruce": (384, 0),
    "birch": (288, 0),
}


def pack(atlas_path: Path, source_dir: Path) -> None:
    with Image.open(atlas_path) as opened:
        atlas = opened.convert("RGBA")
    if atlas.size != (480, 224):
        raise ValueError(f"Expected a 480 x 224 atlas, got {atlas.size}")

    for name, origin in TREE_SLOTS.items():
        with Image.open(source_dir / f"{name}.png") as opened:
            sprite = opened.convert("RGBA")
        if sprite.size != (96, 96) or sprite.getchannel("A").getbbox() is None:
            raise ValueError(f"Expected a nonempty native 96 x 96 {name} sprite")
        atlas.paste(sprite, origin)

    with Image.open(source_dir / "snag.png") as opened:
        snag = opened.convert("RGBA")
    if snag.size != (32, 32) or snag.getchannel("A").getbbox() is None:
        raise ValueError("Expected a nonempty native 32 x 32 snag sprite")
    snag_slot = Image.new("RGBA", (96, 96))
    snag_slot.alpha_composite(snag, ((96 - snag.width) // 2, 90 - snag.height))
    atlas.paste(snag_slot, (96, 96))
    atlas.save(atlas_path)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--atlas", type=Path, default=ATLAS)
    parser.add_argument("--sources", type=Path, default=SOURCES)
    args = parser.parse_args()
    pack(args.atlas, args.sources)
    print(f"Packed six native 96 x 96 trees and one native 32 x 32 snag into {args.atlas}")


if __name__ == "__main__":
    main()
