"""Legacy packer for existing forest art; do not use it to generate new sprites."""

import argparse
from pathlib import Path

from PIL import Image, ImageDraw


ART = Path(__file__).resolve().parents[1] / "art"

# Order matches the atlas slots. The raw files are generated with 30 steps and CFG 4.
TREES = [
    ("ancient_cedar_tree_broad_layered_evergreen_canopy_71_0.png", "cedar"),
    ("old_gnarled_oak_tree_spreading_dark_green_crown_exposed_roots_71_1.png", "oak"),
    ("tall_redwood_tree_massive_reddish_trunk_dark_green_branches_71_2.png", "redwood"),
    ("weeping_willow_tree_moss_green_drooping_leaves_71_0.png", "willow"),
    ("snowless_spruce_tree_dark_evergreen_drooping_branches_71_2.png", "spruce"),
    ("silver_birch_tree_pale_bark_yellow_green_leaves_71_0.png", "birch"),
    ("tangled_exposed_tree_roots_71_3.png", "snag"),
]
PROPS = [
    ("cluster_of_amber_woodland_mushrooms_71_0.png", "mushrooms"),
    ("red_shelf_fungi_on_a_dead_stump_71_2.png", "fungi"),
    ("lichen_covered_gray_boulder_71_3.png", "stone"),
    ("woodland_fern_dark_green_71_2.png", "fern"),
    ("hollow_fallen_log_with_moss_71_1.png", "log"),
]
WORKER_PROPS = [
    "decay/top_down_orange_chanterelle_mushroom_cluster_137_2.png",
    "decay/top_down_dark_gray_inkcap_mushroom_cluster_137_0.png",
    "decay/top_down_tiny_white_mushrooms_on_a_brown_log_137_1.png",
    "decay/top_down_twisted_broken_branch_covered_in_green_moss_137_2.png",
    "floor/top_down_low_trailing_ivy_with_dark_green_leaves_191_0.png",
    "floor/top_down_wood_sorrel_cluster_light_green_heart_leaves_191_2.png",
    "floor/top_down_oak_acorns_with_dark_caps_191_2.png",
    "banks/top_down_mossy_granite_slabs_bluish_gray_stones_83_1.png",
    "banks/top_down_cluster_of_smooth_blue_gray_river_stones_83_1.png",
    "banks/top_down_small_clump_of_cattails_brown_heads_green_leaves_83_1.png",
]


def sprite(path, kind="prop"):
    image = Image.open(path).convert("RGBA")
    if image.size != (32, 32) or image.getchannel("A").getextrema() != (0, 255):
        raise ValueError(f"Expected a transparent 32 x 32 model sprite at {path}")
    # Desaturate bright pixels and lift near-black outlines into the glade's woodland palette.
    pixels = []
    for red, green, blue, alpha in image.getdata():
        if alpha == 0:
            pixels.append((0, 0, 0, 0))
            continue
        value = 0.30 * red + 0.59 * green + 0.11 * blue
        if value < 39:
            rgb = (red * 0.48 + 24, green * 0.54 + 32, blue * 0.50 + 26)
        elif kind == "birch" and red > 120 and green >= red * 0.79:
            # Keep light bark readable but soften the model's nearly white highlights.
            rgb = (red * 0.69 + 25, green * 0.69 + 23, blue * 0.72 + 26)
        else:
            rgb = (red * 0.72 + value * 0.10 + 12, green * 0.72 + value * 0.10 + 15,
                   blue * 0.63 + value * 0.15 + 16)
        pixels.append((*map(round, rgb), alpha))
    image.putdata(pixels)
    return image.crop(image.getbbox())


def selective_outline(image):
    """Tint near-black contour pixels from the local subject hue without softening edges."""
    source = image.convert("RGBA")
    result = source.copy()
    source_pixels = source.load()
    result_pixels = result.load()
    width, height = source.size
    offsets = [(dx, dy) for dy in (-1, 0, 1) for dx in (-1, 0, 1) if dx or dy]

    def luminance(color):
        return 0.30 * color[0] + 0.59 * color[1] + 0.11 * color[2]

    for y in range(height):
        for x in range(width):
            red, green, blue, alpha = source_pixels[x, y]
            if alpha == 0 or luminance((red, green, blue)) > 58:
                continue
            neighbor_colors = []
            touches_transparency = False
            for dx, dy in offsets:
                nx, ny = x + dx, y + dy
                if not (0 <= nx < width and 0 <= ny < height):
                    touches_transparency = True
                    continue
                neighbor = source_pixels[nx, ny]
                if neighbor[3] == 0:
                    touches_transparency = True
                elif luminance(neighbor[:3]) >= 48:
                    neighbor_colors.append(neighbor[:3])
            if not touches_transparency or not neighbor_colors:
                continue
            count = float(len(neighbor_colors))
            tone = tuple(sum(color[channel] for color in neighbor_colors) / count for channel in range(3))
            result_pixels[x, y] = tuple(
                round(base * 0.66 + local_tone * 0.34) for base, local_tone in zip((red, green, blue), tone)
            ) + (alpha,)
    return result


def enlarge_tree(image, scale):
    # Interpolate edges, then snap back to the sprite's own colors and a hard alpha edge.
    # This gives diagonal boundaries smaller steps while preserving the model's palette.
    colors = sorted({(r, g, b) for r, g, b, a in image.getdata() if a})
    palette = Image.new("P", (1, 1))
    palette.putpalette([value for color in colors + [colors[0]] * (256 - len(colors)) for value in color])
    enlarged = image.resize((image.width * scale, image.height * scale), Image.Resampling.BILINEAR)
    alpha = enlarged.getchannel("A").point(lambda value: 255 if value >= 128 else 0)
    enlarged = enlarged.convert("RGB").quantize(palette=palette, dither=Image.Dither.NONE).convert("RGBA")
    enlarged.putalpha(alpha)
    return enlarged


def place(atlas, origin, image, scale, slot):
    if scale > 1:
        image = enlarge_tree(image, scale)
    layer = Image.new("RGBA", (slot, slot))
    light_foot = slot - (8 if slot == 96 else 4)
    if image.width > slot or image.height > light_foot:
        raise ValueError(f"Sprite {image.size} exceeds its {slot}px slot")
    shadow_width = min(image.width - 2, 50 if slot == 96 else 22)
    draw = ImageDraw.Draw(layer)
    draw.ellipse((slot//2 - shadow_width//2, light_foot - 4,
                  slot//2 + shadow_width//2, light_foot + 3), fill=(25, 36, 28, 115))
    layer.alpha_composite(image, ((slot-image.width)//2, light_foot-image.height))
    atlas.alpha_composite(layer, origin)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("raw", type=Path, help="Original seed-71 pixelart-50m batch directory")
    parser.add_argument("worker", type=Path, help="Complementary banks, decay, and floor batch directory")
    parser.add_argument("--out", type=Path, default=ART / "forest_props.png", help="Atlas output path")
    args = parser.parse_args()
    atlas = Image.new("RGBA", (480, 224))
    for index, (filename, kind) in enumerate(TREES):
        place(atlas, (index % 5 * 96, index // 5 * 96), sprite(args.raw / filename, kind), 3, 96)
    for index, (filename, kind) in enumerate(PROPS):
        place(atlas, (index * 32, 192), selective_outline(sprite(args.raw / filename, kind)), 1, 32)
    for index, filename in enumerate(WORKER_PROPS, start=len(PROPS)):
        image = selective_outline(sprite(args.worker / filename))
        if "acorns" in filename:
            image.thumbnail((15, 13), Image.Resampling.NEAREST)
        elif "wood_sorrel" in filename:
            image.thumbnail((22, 21), Image.Resampling.NEAREST)
        place(atlas, (index * 32, 192), image, 1, 32)
    args.out.parent.mkdir(parents=True, exist_ok=True)
    atlas.save(args.out)


if __name__ == "__main__":
    main()
