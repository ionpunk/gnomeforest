"""Deterministically normalize the three selected GNOME-76 concept sprites."""

from pathlib import Path

from PIL import Image


ROOT = Path(__file__).resolve().parents[1]
RAW = ROOT / ".development/gnome76-trace-batch/raw"
OUTPUT = ROOT / "art/resident_traces.png"
PREVIEW = ROOT / ".development/gnome76-trace-batch/normalized_preview.png"
SLOTS = [
    ("forage", "top_down_tiny_partly_eaten_berry_twig_with_several_red_berries_and_a_few_fallen_leaves_773_0.png"),
    ("graze", "top_down_small_chewed_clover_sprig_with_clipped_heart_leaves_on_dark_mossy_soil_773_0.png"),
    ("den_nest", "top_down_small_shallow_nest_scuff_made_of_two_bent_twigs_and_leaf_litter_773_1.png"),
]
PALETTE = [
    "#172c29", "#1b302a", "#20382d", "#254135", "#2a4736", "#304d38",
    "#325340", "#365741", "#426147", "#436449", "#4b6c48", "#57774d",
    "#657746", "#859056", "#302f29", "#3a3128", "#463a2e", "#514034",
    "#554530", "#604839", "#77573f", "#846043", "#89654a", "#9a7150",
    "#a95143", "#c56751", "#e3ad7d", "#d9ac79", "#b18e6a", "#f3ce85",
]


def nearest(color: tuple[int, int, int], colors: list[tuple[int, int, int]]) -> tuple[int, int, int]:
    return min(colors, key=lambda item: sum((a - b) ** 2 for a, b in zip(color, item)))


def normalize(name: str, path: str) -> Image.Image:
    image = Image.open(RAW / path).convert("RGBA")
    alpha = image.getchannel("A")
    bbox = alpha.getbbox()
    if bbox is None:
        raise ValueError(f"empty sprite: {path}")
    cropped = image.crop(bbox)
    cropped.thumbnail((16, 16), Image.Resampling.NEAREST)
    colors = [tuple(bytes.fromhex(value.removeprefix("#"))) for value in PALETTE]
    rgba = cropped.load()
    for y in range(cropped.height):
        for x in range(cropped.width):
            r, g, b, a = rgba[x, y]
            if a:
                if name == "graze" and r > 150 and g > 140 and b > 130:
                    mapped = (101, 119, 70) if (x + y) % 3 else (75, 108, 72)
                else:
                    mapped = nearest((r, g, b), colors)
                rgba[x, y] = (*mapped, 255)
    canvas = Image.new("RGBA", (32, 32), (0, 0, 0, 0))
    canvas.alpha_composite(cropped, ((32 - cropped.width) // 2, (32 - cropped.height) // 2))
    return canvas


def main() -> None:
    sprites = [(name, normalize(name, path)) for name, path in SLOTS]
    atlas = Image.new("RGBA", (32 * len(sprites), 32), (0, 0, 0, 0))
    preview_image = Image.new("RGBA", (32 * len(sprites), 64), (0, 0, 0, 0))
    terrain = Image.open(ROOT / "art/glade_terrain.png").convert("RGBA")
    floor = terrain.crop((0, 0, 32, 32))
    for index, (name, sprite) in enumerate(sprites):
        atlas.alpha_composite(sprite, (index * 32, 0))
        tile = floor.copy()
        subdued = sprite.copy()
        subdued.putalpha(subdued.getchannel("A").point(lambda alpha: round(alpha * 0.76)))
        tile.alpha_composite(subdued)
        preview_image.alpha_composite(tile, (index * 32, 0))
        preview_image.alpha_composite(sprite, (index * 32, 32))
    OUTPUT.parent.mkdir(parents=True, exist_ok=True)
    atlas.save(OUTPUT, optimize=False)
    preview_image.save(PREVIEW, optimize=False)
    print(f"wrote {OUTPUT} ({atlas.width}x{atlas.height}, {len(sprites)} transparent 32x32 cells)")
    print(f"preview {PREVIEW}")


if __name__ == "__main__":
    main()
