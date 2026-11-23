"""Legacy packer for existing assets; new sprite generation uses ComfyUI only."""

from pathlib import Path

from PIL import Image, ImageOps

ROOT = Path(__file__).resolve().parents[1]
FISH = ROOT / "art" / "fish.png"
FOREST = ROOT / "art" / "forest_props.png"


def candidate(folder: Path, prefix: str) -> Path:
    paths = sorted(path for path in folder.glob("*.png") if path.name.startswith(prefix))
    if len(paths) < 4:
        raise FileNotFoundError(f"Expected four generated candidates for {prefix!r} in {folder}")
    return paths[3]


def transparent_candidate(path: Path) -> Image.Image:
    image = Image.open(path).convert("RGBA")
    if image.size != (32, 32) or image.getchannel("A").getextrema() != (0, 255):
        raise ValueError(f"Expected a 32 x 32 generated sprite with real transparency: {path}")
    return image


def centered_fish(image: Image.Image) -> Image.Image:
    bounds = image.getchannel("A").getbbox()
    if bounds is None:
        raise ValueError("Generated fish sprite is empty")
    subject = image.crop(bounds)
    subject = subject.resize((18, 26), Image.Resampling.NEAREST)
    frame = Image.new("RGBA", (32, 32))
    frame.alpha_composite(subject, ((32 - subject.width) // 2, (32 - subject.height) // 2))
    return frame


def pack_fish(path: Path) -> None:
    source = centered_fish(transparent_candidate(path))
    sheet = Image.open(FISH).convert("RGBA")
    if sheet.size != (96, 128):
        raise ValueError(f"Expected a 96 x 128 fish sheet, got {sheet.size}")
    # SpriteFrames rows are down, left, right, up. Reuse the generated overhead pose
    # for both vertical directions by flipping its depth axis, never its side profile.
    for row, pose in ((0, ImageOps.flip(source)), (3, source)):
        for frame in range(3):
            sheet.paste(pose, (frame * 32, row * 32))
    sheet.save(FISH)


def pack_sticks(path: Path) -> None:
    image = transparent_candidate(path)
    bounds = image.getchannel("A").getbbox()
    if bounds is None:
        raise ValueError("Generated stick pile is empty")
    subject = image.crop(bounds)
    scale = min(78 / subject.width, 70 / subject.height)
    size = (round(subject.width * scale), round(subject.height * scale))
    subject = subject.resize(size, Image.Resampling.NEAREST)
    slot = Image.new("RGBA", (96, 96))
    slot.alpha_composite(subject, ((96 - subject.width) // 2, 90 - subject.height))
    atlas = Image.open(FOREST).convert("RGBA")
    if atlas.size != (480, 224):
        raise ValueError(f"Expected a 480 x 224 forest atlas, got {atlas.size}")
    atlas.paste(slot, (96, 96))
    atlas.save(FOREST)


def main() -> None:
    import argparse

    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--fish-dir", type=Path, default=ROOT / ".development" / "gnome122-fish-v2")
    parser.add_argument("--stick-dir", type=Path, default=ROOT / ".development" / "gnome122-sprites")
    args = parser.parse_args()
    fish = candidate(args.fish_dir, "north_facing_top_down_orange_pond_fish")
    sticks = candidate(args.stick_dir, "small_crossed_pile_of_forest_sticks")
    pack_fish(fish)
    pack_sticks(sticks)
    print(f"Packed generated fish candidate {fish.name}")
    print(f"Packed generated stick-pile candidate {sticks.name}")


if __name__ == "__main__":
    main()
