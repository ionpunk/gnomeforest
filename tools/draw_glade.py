"""Build the glade's original pixel-art terrain and props atlas with Pillow."""
from pathlib import Path
from random import Random
from math import exp, hypot, sin

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[1]

TILE_SIZE = 32
CENTER = (16, 16)
EXITS = [(16, 0), (32, 16), (16, 32), (0, 16)]
TRAIL_COLORS = [(7, "#69704d"), (5.5, "#817951"), (4.5, "#908057")]
BROOK_COLORS = [
    (12, "#747f59"), (10, "#4a6250"), (8.5, "#35595d"), (6, "#407478"),
]


def grass_tile(seed):
    detail = Random(seed)
    tile = Image.new("RGBA", (TILE_SIZE, TILE_SIZE), "#586a46")
    draw = ImageDraw.Draw(tile)
    for _ in range(34):
        x, y = detail.randrange(2, 29), detail.randrange(2, 30)
        color = detail.choice(["#536542", "#5d7049", "#60724b"])
        draw.line((x, y, x + detail.randrange(3), y), fill=color)
    for x, y in [(7, 8), (23, 22)] if seed % 2 == 0 else [(19, 9), (10, 23)]:
        draw.line((x - 2, y - 1, x, y + 1, x + 1, y - 2), fill="#62774b")
        draw.point((x + 3, y), fill="#687b50")
    return tile


def segments_for(mask):
    exits = [point for i, point in enumerate(EXITS) if mask & (1 << i)]
    if len(exits) == 2 and sum(exits[0][i] != exits[1][i] for i in range(2)) == 2:
        # A cubic with both controls at the center rounds the corner and meets
        # the neighboring tile at a right angle to its edge.
        start, end = exits
        curve = [
            tuple((1 - t) ** 3 * start[i] + 3 * t * (1 - t) * CENTER[i] + t**3 * end[i]
                  for i in range(2))
            for t in (step / 8 for step in range(9))
        ]
        return list(zip(curve, curve[1:]))
    return [(CENTER, point) for point in exits]


def distance_to_segment(x, y, start, end):
    dx, dy = end[0] - start[0], end[1] - start[1]
    projection = ((x - start[0]) * dx + (y - start[1]) * dy) / (dx * dx + dy * dy)
    t = min(1, max(0, projection))
    return hypot(x - start[0] - t * dx, y - start[1] - t * dy)


def route_tile(mask, colors, accents):
    tile = Image.new("RGBA", (TILE_SIZE, TILE_SIZE))
    if mask == 0:
        return tile
    draw = ImageDraw.Draw(tile)
    detail = Random(mask)
    segments = segments_for(mask)
    for y in range(TILE_SIZE):
        for x in range(TILE_SIZE):
            distance = min(distance_to_segment(x + .5, y + .5, a, b) for a, b in segments)
            interior = 3 <= x < 29 and 3 <= y < 29
            if interior:
                distance += 0.42 * sin(x / 2.1 + y / 3.0)
            for width, color in reversed(colors):
                if distance <= width:
                    draw.point((x, y), fill=color)
                    break
            if interior and distance < colors[-1][0] - 1 and detail.randrange(12) == 0:
                draw.line((x - 1, y, x, y), fill=detail.choice(accents))
    return tile


def prop_canvas(size=(32, 32)):
    return Image.new("RGBA", size)


def edible_icon(directory, name):
    path = directory / "edible_items" / f"{name}.png"
    with Image.open(path) as source:
        sprite = source.convert("RGBA")
    if sprite.size != (16, 16):
        raise ValueError(f"{path} must be a normalized 16x16 sprite")
    alpha_values = set(sprite.getchannel("A").tobytes())
    if 255 not in alpha_values or alpha_values - {0, 255}:
        raise ValueError(f"{path} must have a hard alpha edge and opaque pixels")
    return sprite


def food_cue(icon, placements):
    tile = prop_canvas()
    for x, y, flipped in placements:
        sprite = icon.transpose(Image.Transpose.FLIP_LEFT_RIGHT) if flipped else icon
        tile.alpha_composite(sprite, (x, y))
    return tile


def stump_prop():
    """Meeting stump with a bright cut face, bark rim, roots and blue-green moss."""
    tile = prop_canvas()
    draw = ImageDraw.Draw(tile)
    draw.ellipse((3, 20, 29, 30), fill="#263b36")
    draw.polygon([(7, 15), (24, 15), (25, 23), (22, 27), (18, 25),
                  (15, 29), (12, 25), (8, 27), (6, 22)], fill="#493d32")
    draw.polygon([(9, 16), (23, 16), (23, 22), (19, 25), (15, 23),
                  (11, 25), (8, 21)], fill="#735039")
    draw.ellipse((5, 7, 26, 20), fill="#342f2a")
    draw.ellipse((7, 7, 24, 18), fill="#b17b49")
    draw.ellipse((9, 9, 22, 16), fill="#d0a064")
    draw.arc((9, 8, 22, 17), 12, 335, fill="#8c5d3d", width=1)
    draw.arc((12, 10, 20, 15), 25, 325, fill="#e0b474", width=1)
    draw.point((15, 12), fill="#805338")
    draw.line((6, 12, 8, 10, 9, 11), fill="#547064", width=2)
    draw.line((21, 8, 23, 9, 24, 11), fill="#64806b", width=2)
    draw.point((8, 14), fill="#8caa83")
    return tile


def bridge_prop():
    """Native-size 96x32 bridge deck, with every board spanning the creek."""
    tile = Image.new("RGBA", (96, 32))
    draw = ImageDraw.Draw(tile)
    draw.rounded_rectangle((0, 3, 95, 29), radius=2, fill="#263b38")
    draw.rectangle((2, 4, 93, 6), fill="#456159")
    draw.rectangle((2, 26, 93, 28), fill="#37473d")
    woods = ["#89613f", "#9b7047", "#80603f", "#a47a4d"]
    for board in range(24):
        left = 2 + board * 4
        shade = woods[(board * 7 + board // 4) % len(woods)]
        draw.rectangle((left, 7, left + 2, 25), fill=shade)
        draw.line((left, 7, left + 2, 7), fill="#b48a58")
        draw.line((left + 3, 8, left + 3, 25), fill="#4c4637")
        if board % 5 == 2:
            draw.point((left + 1, 14 + board % 4), fill="#526c5c")
            draw.point((left + 1, 15 + board % 4), fill="#6f896b")
        if board % 6 == 1:
            draw.point((left + 1, 11), fill="#594536")
    for x in (2, 91):
        draw.rectangle((x, 2, x + 2, 6), fill="#40584e")
        draw.rectangle((x, 25, x + 2, 29), fill="#34473e")
    draw.line((0, 3, 95, 3), fill="#668072")
    return tile


def bush(draw, x, y):
    # Smaller split bushes fit fully within each 32px world cell.
    draw.ellipse((x-6, y-5, x+6, y+5), fill="#314b36")
    draw.ellipse((x-5, y-5, x+4, y+2), fill="#657746")
    draw.line((x-4, y-2, x+4, y-3), fill="#859056")


def hut_prop():
    """Reauthor the former hut crop at its exact 96x96 world-relative footprint."""
    image = Image.new("RGBA", (96, 96))
    draw = ImageDraw.Draw(image)
    draw.ellipse((13, 67, 83, 90), fill="#3b4731")
    draw.rounded_rectangle((21, 36, 73, 81), radius=10, fill="#453625")
    draw.rounded_rectangle((24, 38, 70, 77), radius=8, fill="#be9161")
    draw.polygon([(25,46),(61,44),(56,75),(29,75),(23,72)], fill="#d3a974")
    draw.ellipse((39,51,54,68), fill="#554530")
    draw.rectangle((39,58,54,77), fill="#554530")
    draw.ellipse((42,54,51,67), fill="#846043")
    draw.rectangle((42,61,51,75), fill="#846043")
    draw.point((49,69), fill="#f3ce85")
    draw.rectangle((37,76,57,79), fill="#9a8d66")
    draw.rectangle((27,53,35,63), fill="#655033")
    draw.rectangle((29,55,33,61), fill="#ecc57c")
    draw.polygon([(5,43),(7,34),(16,22),(27,12),(37,8),(52,7),(63,11),(76,20),(84,30),(88,41),(82,47),(67,49),(47,46),(25,50),(12,49)], fill="#492c30")
    draw.polygon([(8,41),(11,32),(21,21),(38,11),(53,10),(64,15),(76,24),(84,34),(84,41),(68,44),(46,40),(25,45),(14,45)], fill="#a95143")
    draw.polygon([(14,34),(23,22),(38,14),(51,13),(67,18),(75,28),(64,28),(48,25),(36,29),(27,31)], fill="#c56751")
    for x,y,w,h in [(20,32,8,4),(30,22,10,5),(50,17,9,4),(61,27,11,6),(73,34,6,3),(38,34,8,4)]:
        draw.ellipse((x,y,x+w,y+h), fill="#e3ad7d")
        draw.line((x+2,y+1,x+w-1,y+1), fill="#f5c79a")
    return image


def garden_prop():
    """Draw the stable 3x2 bare-bed footprint; crop stages are transparent atlas cues."""
    image = Image.new("RGBA", (96, 64))
    draw = ImageDraw.Draw(image)
    draw.polygon([(26,18),(93,13),(95,20),(95,49),(93,52),(27,50),(18,38)], fill="#3d442d")
    for y in (21,32,43):
        draw.polygon([(31,y-4),(91,y-6),(95,y+2),(29,y+3)], fill="#715135")
        draw.line((31,y-3,91,y-5), fill="#94623f")
    for x in (22,42,65,88,94):
        draw.line((x,47,x,52), fill="#a78458")
        draw.line((x,48,min(x+13,95),47), fill="#806345")
    return image


def tree_tile(variant):
    tile = prop_canvas((64, 64))
    draw = ImageDraw.Draw(tile)
    palettes = [
        ("#1b302a", "#2a4736", "#365741", "#4b6c48"),
        ("#20382d", "#304d38", "#426147", "#57774d"),
        ("#172c29", "#254135", "#325340", "#436449"),
        ("#293e30", "#39533b", "#506c45", "#607b4c"),
    ]
    shadow, base, middle, light = palettes[variant]
    x_shift = (-2, 1, 0, 2)[variant]
    canopy_top = (2, 5, 0, 3)[variant]
    height = (1.0, 0.90, 1.06, 0.96)[variant]
    def shape(points, color):
        adjusted = [(x + x_shift, canopy_top + round((y - 2) * height)) for x, y in points]
        draw.polygon(adjusted, fill=color)
    # Compact four-tier evergreen; the center trunk meets the canopy and the tile foot.
    draw.ellipse((13 + x_shift, 47, 51 + x_shift, 54), fill=(23, 35, 27, 120))
    draw.rectangle((29 + x_shift, 43, 34 + x_shift, 59), fill="#463a2e")
    shape([(31,2),(24,14),(27,13),(18,24),(22,23),(12,35),(18,34),(7,44),(20,48),(32,46),(44,48),(57,43),(47,31),(52,31),(41,18),(44,18),(34,5)], shadow)
    shape([(31,4),(25,16),(28,15),(20,25),(24,25),(16,36),(23,35),(19,43),(31,41),(43,44),(52,40),(43,30),(47,29),(38,18),(41,18),(34,7)], base)
    shape([(31,5),(24,18),(30,17),(23,28),(31,27),(22,37),(31,35),(38,39),(42,35),(36,24),(39,23)], middle)
    shape([(31,8),(27,17),(32,16),(29,23),(34,21)], light)
    return tile


def moss(draw, x, y, width, height, seed):
    detail = Random(seed)
    for _ in range(width * height // 4):
        dx, dy = detail.randint(-width, width), detail.randint(-height, height)
        if (dx / width) ** 2 + (dy / height) ** 2 < 1:
            shade = detail.choice(("#384933", "#53623a", "#677447", "#778352", "#8b9262"))
            draw.line((x + dx, y + dy, x + dx + detail.randrange(1, 4), y + dy), fill=shade)


def shelf(draw, x, y, radius):
    draw.ellipse((x - radius, y - 2, x + radius, y + 4), fill="#332c29")
    draw.ellipse((x - radius, y - 2, x + radius - 1, y + 2), fill="#a36c47")
    draw.line((x - radius + 2, y - 1, x + radius - 2, y - 1), fill="#d9ac79")
    draw.line((x - radius + 2, y + 3, x + radius - 2, y + 3), fill="#b18e6a")


def old_growth(seed):
    image = prop_canvas((96, 96))
    ground = ImageDraw.Draw(image)
    ground.ellipse((4, 63, 91, 90), fill=(14, 28, 23, 120))
    bark = prop_canvas((96, 96))
    draw = ImageDraw.Draw(bark)
    draw.polygon([(30, 12), (37, 7), (56, 7), (66, 14), (60, 31), (61, 50), (67, 63),
                  (79, 70), (82, 77), (92, 82), (78, 81), (69, 75), (61, 73),
                  (66, 86), (75, 93), (62, 91), (55, 85), (49, 79), (41, 83),
                  (29, 91), (17, 92), (29, 84), (33, 75), (22, 77), (13, 83),
                  (3, 83), (15, 76), (19, 70), (28, 64), (34, 52), (34, 29)],
                 fill="#302f29")
    draw.polygon([(34, 16), (47, 10), (59, 16), (56, 32), (57, 52), (62, 65),
                  (76, 72), (79, 77), (67, 74), (54, 68), (55, 79), (62, 88),
                  (55, 84), (49, 74), (42, 76), (27, 88), (36, 73), (32, 71),
                  (18, 78), (24, 71), (33, 64), (38, 51), (38, 33)], fill="#514034")
    draw.polygon([(41, 15), (50, 14), (47, 37), (49, 58), (43, 71), (24, 83),
                  (35, 70), (42, 52), (41, 36)], fill="#77573f")
    draw.line([(54, 19), (52, 39), (54, 61), (67, 71), (73, 72)], fill="#89654a", width=2)
    draw.line([(39, 22), (41, 38), (39, 55), (32, 67), (23, 73)], fill="#9a7150")
    draw.line([(47, 40), (47, 58), (45, 65), (43, 72), (41, 75)], fill="#aa7955")
    detail = Random(seed)
    for _ in range(260):
        x, y = detail.randrange(10, 86), detail.randrange(23, 91)
        length = detail.randrange(1, 5)
        if bark.getpixel((x, y))[3] and bark.getpixel((x, y + length))[3]:
            color = detail.choice(("#9e7555", "#604839", "#3c342c", "#46372d", "#69503c"))
            draw.line((x, y, x, y + length), fill=color)
    draw.ellipse((46, 47, 54, 62), fill="#3a3128")
    draw.ellipse((48, 49, 52, 59), fill="#221d19")
    draw.arc((45, 46, 55, 63), 50, 245, fill="#ac805c")
    moss(draw, 41, 51, 5, 11, seed + 1)
    moss(draw, 32, 70, 16, 5, seed + 2)
    moss(draw, 59, 77, 12, 5, seed + 3)
    for x, y, radius in [(37, 59, 5), (33, 63, 6), (60, 69, 6), (66, 72, 4)]:
        shelf(draw, x, y, radius)
    image.alpha_composite(bark)
    canopy = ImageDraw.Draw(image)
    crowns = [(22, 17, 22, 11), (71, 17, 23, 11), (46, 12, 29, 11),
              (31, 25, 20, 10), (62, 24, 25, 11), (48, 21, 23, 10)]
    for index, (x, y, rx, ry) in enumerate(crowns):
        canopy.polygon([(x-rx,y), (x-rx+6,y-5), (x-7,y-ry), (x+9,y-ry+2),
                        (x+rx-4,y-5), (x+rx,y+3), (x+rx-9,y+ry),
                        (x+4,y+ry-2), (x-7,y+ry+1), (x-rx+4,y+6)], fill="#203329")
        color = ("#304837", "#2b4333", "#3a5239")[index % 3]
        canopy.polygon([(x-rx+5,y-1), (x-9,y-ry+4), (x-4,y-ry+2), (x+6,y-ry+3),
                        (x+rx-8,y-4), (x+rx-4,y), (x+8,y+3), (x+1,y+1),
                        (x-8,y+4), (x-14,y+3)], fill=color)
        for cluster in range(5):
            px = x + detail.randrange(-rx+8, rx-6)
            py = y + detail.randrange(-ry+4, 2)
            canopy.line((px-2,py+1,px,py,px+3,py), fill=detail.choice(("#466044", "#3c5438", "#5a6947")))
    return image


def forest_floor(kind, seed):
    image = prop_canvas((32, 32))
    draw = ImageDraw.Draw(image)
    if kind == "mushrooms":
        draw.ellipse((1, 21, 30, 29), fill=(22, 37, 27, 105))
        for x, y, radius in [(8, 19, 4), (17, 12, 8), (25, 20, 5)]:
            draw.line((x, y+1, x-1, y+8), fill="#d4bc8b", width=2)
            draw.ellipse((x-radius, y-4, x+radius, y+3), fill="#633e35")
            draw.ellipse((x-radius, y-5, x+radius-1, y+1), fill="#a75b43")
            draw.arc((x-radius+1, y-4, x+radius-2, y+1), 195, 315, fill="#d78e60")
            draw.point((x-1, y-3), fill="#f1cf96")
    elif kind == "lichen":
        draw.polygon([(2,22),(5,15),(11,11),(19,10),(25,13),(30,20),(26,25),
                      (18,27),(8,27)], fill="#303a36")
        draw.polygon([(5,19),(11,13),(19,11),(25,14),(27,18),(22,22),(12,23)],
                     fill="#69776a")
        for x, y in [(11, 18), (16, 15), (22, 18)]:
            draw.line((x-3,y+1,x-1,y-1,x+1,y,x+3,y-1), fill="#a2ae88", width=2)
        moss(draw, 16, 24, 11, 4, seed)
    elif kind == "fern":
        for x, y in [(4, 14), (9, 8), (15, 5), (23, 8), (29, 15), (28, 23)]:
            line = [(16, 28), ((16+x)//2, y+5), (x, y)]
            draw.line(line, fill="#3d5b38", width=3)
            draw.line(line, fill="#809858")
            for step in range(2, 6):
                px = round(x + (16-x) * step / 8)
                py = round(y + (28-y) * step / 8)
                draw.line((px-3,py-2,px,py,px+3,py-3), fill="#637f48")
    else:
        moss(draw, 13, 18, 11, 7, seed)
        moss(draw, 22, 23, 7, 4, seed + 1)
    return image


def nurse_log():
    image = prop_canvas((64, 32))
    draw = ImageDraw.Draw(image)
    draw.ellipse((1,15,62,29), fill=(20,32,24,140))
    draw.polygon([(5,12),(14,7),(25,9),(38,7),(50,8),(61,12),(62,21),(55,26),
                  (46,24),(29,26),(17,25),(9,27),(3,23)], fill="#382f27")
    draw.polygon([(8,13),(14,9),(29,12),(41,9),(53,11),(58,15),(45,17),(28,17),
                  (15,20),(5,19)], fill="#76523d")
    for y, color in [(14,"#9c7454"), (17,"#624635"), (22,"#836243")]:
        draw.line((10,y,25,y+2,39,y-1,57,y), fill=color)
    draw.ellipse((48,11,63,25), fill="#a07953")
    draw.ellipse((51,13,61,23), fill="#4c392d")
    draw.ellipse((53,15,60,22), fill="#22211d")
    moss(draw, 25, 12, 18, 4, 230)
    shelf(draw, 18, 21, 6)
    shelf(draw, 28, 24, 4)
    return image


def root_tangle():
    image = prop_canvas((64, 32))
    draw = ImageDraw.Draw(image)
    draw.ellipse((2, 11, 62, 30), fill=(20, 34, 27, 110))
    branches = [
        ([(3,22),(10,18),(15,10),(25,9),(34,16),(44,17),(51,10),(61,7)], 6),
        ([(9,29),(17,26),(24,19),(32,16),(36,7),(45,4),(58,6)], 5),
        ([(17,27),(25,28),(29,24),(39,23),(46,26),(54,25),(61,20)], 4),
        ([(13,8),(20,13),(29,15),(35,14),(42,10)], 3),
        ([(31,22),(35,26),(42,28),(44,30)], 2),
    ]
    for branch, width in branches:
        draw.line(branch, fill="#302c27", width=width + 2)
        draw.line(branch, fill="#604a37", width=width)
        draw.line([(x, y-1) for x, y in branch], fill="#987455")
    moss(draw, 21, 13, 11, 4, 197)
    moss(draw, 42, 22, 12, 5, 202)
    shelf(draw, 50, 22, 4)
    return image


def canopy_light():
    # One sample per 4 world pixels, in the forest's -192,-160 to 608,480 rectangle.
    image = prop_canvas((200, 160))
    sun_pools = [(193, 154, 162, 124), (519, 184, 73, 77), (-86, 242, 82, 43)]
    for j in range(160):
        for i in range(200):
            x, y = i * 4 - 192, j * 4 - 160
            opening = max(exp(-((x-px)/rx)**2 - ((y-py)/ry)**2) for px, py, rx, ry in sun_pools)
            branch = sin((x + 0.8*y) / 31) * sin((y - 0.5*x) / 41)
            leaf = sin(x/9 + sin(y/12)) * sin(y/10 + x/18)
            light = 0.79 * opening + 0.18 * branch + 0.046 * leaf - 0.48
            if light > 0:
                image.putpixel((i, j), (229, 194, 117, round(min(light, 0.24) * 255)))
            else:
                image.putpixel((i, j), (13, 33, 38, round(min(-light, 0.56) * 255)))
    return image


def write_terrain(directory):
    atlas = Image.new("RGBA", (16 * TILE_SIZE, 12 * TILE_SIZE))
    berry_icon = edible_icon(directory, "berry")
    clover_icon = edible_icon(directory, "clover")
    tiles = [(x, 0, grass_tile(x)) for x in range(4)]
    for mask in range(1, 16):
        tiles.extend([
            (mask, 1, route_tile(mask, TRAIL_COLORS, ["#9e8d61", "#81744f"])),
            (mask, 2, route_tile(mask, BROOK_COLORS, ["#58858a", "#3c686c"])),
        ])
    # Shared bases avoid a checkerboard; only the pixel clusters vary by tile.
    for variant in range(8):
        base = "#344536" if variant < 4 else "#485640"
        tile = Image.new("RGBA", (32, 32), base)
        draw = ImageDraw.Draw(tile)
        detail = Random(800 + variant)
        mark_colors = (["#2e4034", "#40523d", "#465541", "#344637"] if variant < 4
                       else ["#415039", "#526246", "#596949", "#48583f"])
        for _ in range(36):
            x, y = detail.randrange(2, 30), detail.randrange(2, 30)
            draw.line((x, y, min(30, x+detail.randrange(1, 3)), y), fill=detail.choice(mark_colors))
        for x, y in [(7,8),(23,22)] if variant % 2 == 0 else [(19,9),(10,23)]:
            draw.line((x-2,y-1,x,y+1,x+1,y-2), fill=mark_colors[-1])
        tiles.append((4 + variant, 0, tile))
    for x, y, tile in tiles:
        atlas.alpha_composite(tile, (x * 32, y * 32))

    # World-relative landmarks are self-contained and fit their declared atlas footprints.
    atlas.alpha_composite(hut_prop(), (0, 96))
    atlas.alpha_composite(garden_prop(), (3 * 32, 3 * 32))

    # Four 2x2 authored evergreen variants. Every pixel stays inside its 64x64 slot.
    for i, x in enumerate((6, 8, 10, 12)):
        atlas.alpha_composite(tree_tile(i), (x * 32, 3 * 32))

    # Single-cell landmarks. Coordinates are atlas cells; world placements are documented below.
    stump = stump_prop()
    atlas.alpha_composite(stump, (0, 6*32))

    mailbox = prop_canvas()
    md = ImageDraw.Draw(mailbox)
    md.rectangle((15,14,18,30), fill="#754e37")
    md.rectangle((7,8,21,18), fill="#483b30")
    md.rectangle((8,10,20,15), fill="#b68657")
    md.line((9,11,14,14,19,11), fill="#e9c682")
    md.line((6,9,12,5,21,8), fill="#a45c45", width=2)
    atlas.alpha_composite(mailbox, (32, 6*32))

    clover = food_cue(clover_icon, [(8, 8, False)])
    atlas.alpha_composite(clover, (64, 6*32))

    # Split original three-bush patch over two adjacent world cells; shift boundary bush 2px west.
    west = prop_canvas(); west_d = ImageDraw.Draw(west)
    bush(west_d, 9, 16); bush(west_d, 23, 16)
    east = prop_canvas(); bush(ImageDraw.Draw(east), 16, 16)
    atlas.alpha_composite(east, (3*32, 6*32))
    atlas.alpha_composite(west, (4*32, 6*32))

    fern = prop_canvas(); fd = ImageDraw.Draw(fern)
    fd.line((16,27,16,10), fill="#6e8849", width=2)
    for y, direction in [(23,-1),(20,1),(17,-1),(14,1),(11,-1)]:
        fd.line((16,y,16+direction*8,y-4), fill="#8e9f58", width=2)
    atlas.alpha_composite(fern, (5*32, 6*32))

    den = prop_canvas(); dd = ImageDraw.Draw(den)
    dd.ellipse((2,19,30,30), fill="#303c2d")
    dd.ellipse((7,14,25,28), fill="#5a6842")
    dd.ellipse((12,20,24,29), fill="#211f1b")
    atlas.alpha_composite(den, (6*32, 6*32))

    # Small floor flourishes, each fully contained in its single-cell atlas slot.
    for col, seed in [(7,31),(8,41)]:
        deco = prop_canvas(); decod = ImageDraw.Draw(deco); detail = Random(seed)
        for _ in range(8):
            px, py = detail.randrange(4,28), detail.randrange(8,28)
            decod.point((px,py), fill=detail.choice(["#a3a463", "#c0b986", "#76884c"]))
        atlas.alpha_composite(deco, (col*32,6*32))

    # Existing 8x11 lantern centers exactly at world (164,102) from cell (160,96).
    lantern = Image.open(directory / "lantern.png").convert("RGBA")
    atlas.alpha_composite(lantern, (9*32, 6*32))

    # One ripe carrot shoulder per garden seedling, positioned in its containing cell.
    def carrot_shoulder(tile, x, y):
        draw = ImageDraw.Draw(tile)
        draw.ellipse((x-2, y-1, x+2, y+2), fill="#df8d3e")
        draw.point((x-1, y), fill="#f1b05a")
        draw.line((x, y-1, x-3, max(0, y-4)), fill="#7e9a4e", width=1)
        draw.line((x, y-1, x+3, max(0, y-4)), fill="#91a65a", width=1)
    cue_cells = [(0, (10,22)), (1, (28,1)), (2, (14,12))]
    for col, (x, y) in cue_cells:
        tile = prop_canvas(); carrot_shoulder(tile, x, y)
        atlas.alpha_composite(tile, (col*32,7*32))

    # Per-bed crop growth cues share the carrot palette and the ripe shoulder anchors.
    def carrot_growth_cue(tile, x, y, stage):
        draw = ImageDraw.Draw(tile)
        stem = "#6d874d"
        leaf = "#7e9a4e"
        highlight = "#91a65a"
        direction = 1 if y < 6 else -1
        if stage == 1:
            draw.line((x, y, x, y+direction*3), fill=stem)
            draw.polygon([(x, y+direction), (x-3, y), (x-1, y+direction*2)], fill=leaf)
            draw.point((x-1, y+direction), fill=highlight)
            draw.polygon([(x, y+direction*2), (x+3, y+direction), (x+2, y+direction*3)], fill=leaf)
            draw.point((x+1, y+direction*2), fill=highlight)
        else:
            draw.line((x, y+direction, x, y+direction*5), fill=stem)
            draw.line((x-1, y+direction*2, x-4, y+direction*4), fill=leaf)
            draw.polygon([(x-2, y+direction*2), (x-5, y+direction*4),
                          (x-3, y+direction*5)], fill=highlight)
            draw.line((x+1, y+direction*2, x+3, y+direction*4), fill=leaf)
            draw.polygon([(x+2, y+direction*2), (x+5, y+direction*4),
                          (x+3, y+direction*5)], fill=highlight)
            draw.point((x-1, y+direction*4), fill=highlight)
            draw.point((x+1, y+direction*5), fill=highlight)

    for cue_index, (x, y) in enumerate(position for _, position in cue_cells):
        growth_x = x - 3 if x > 26 else x
        tile = prop_canvas()
        carrot_growth_cue(tile, growth_x, y, 1)
        atlas.alpha_composite(tile, ((cue_index + 6) * 32, 10 * 32))
        tile = prop_canvas()
        carrot_growth_cue(tile, growth_x, y, 2)
        atlas.alpha_composite(tile, ((cue_index + 9) * 32, 10 * 32))

    # Turnip cues occupy appended row 11, keeping every established atlas coordinate stable.
    def turnip_growth_cue(tile, x, y, stage):
        draw = ImageDraw.Draw(tile)
        direction = 1 if y < 6 else -1
        stem = "#76558a"
        bulb = "#ded2b8"
        bulb_light = "#eadfc8"
        bulb_shadow = "#b488bb"
        leaf = "#6d874d"
        leaf_mid = "#7e9a4e"
        leaf_light = "#91a65a"
        if stage == 1:
            draw.line((x, y, x, y + direction * 3), fill=stem)
            draw.polygon([(x, y + direction), (x - 3, y),
                          (x - 1, y + direction * 3)], fill=leaf_mid)
            draw.polygon([(x, y + direction), (x + 3, y),
                          (x + 1, y + direction * 3)], fill=leaf)
            draw.point((x - 1, y + direction), fill=leaf_light)
            draw.point((x + 1, y + direction), fill=bulb_shadow)
        elif stage == 2:
            # Broader turnip greens and a small lavender shoulder distinguish the leafing bed.
            draw.line((x, y + direction * 2, x, y + direction * 6), fill=stem)
            draw.polygon([(x - 1, y + direction * 2), (x - 5, y + direction * 3),
                          (x - 6, y + direction * 6), (x - 2, y + direction * 5)], fill=leaf)
            draw.polygon([(x + 1, y + direction * 2), (x + 5, y + direction * 3),
                          (x + 6, y + direction * 6), (x + 2, y + direction * 5)], fill=leaf_mid)
            draw.polygon([(x, y + direction * 2), (x - 3, y + direction * 1),
                          (x, y - direction * 1), (x + 3, y + direction * 1)], fill=leaf_mid)
            draw.line((x - 3, y + direction * 4, x - 5, y + direction * 5), fill=leaf_light)
            draw.line((x + 3, y + direction * 4, x + 5, y + direction * 5), fill=leaf_light)
            draw.ellipse((x - 2, y - 1, x + 2, y + 2), fill=bulb_shadow)
            draw.point((x - 1, y), fill=bulb_light)
        else:
            # The ripe bulb is cream with a muted purple cap and a short root tip.
            center_y = y + direction * 3
            draw.ellipse((x - 5, center_y - 3, x + 5, center_y + 4), fill=stem)
            draw.ellipse((x - 4, center_y - 4, x + 4, center_y + 3), fill=bulb)
            draw.ellipse((x - 3, center_y - 4, x + 3, center_y - 1), fill=bulb_shadow)
            draw.line((x, center_y + 3, x - 1, center_y + 6), fill=stem)
            draw.line((x, y + direction * 1, x, y + direction * 4), fill=leaf)
            draw.polygon([(x, y + direction * 2), (x - 5, y + direction * 3),
                          (x - 6, y + direction * 6), (x - 2, y + direction * 5)], fill=leaf_mid)
            draw.polygon([(x, y + direction * 2), (x + 5, y + direction * 3),
                          (x + 6, y + direction * 6), (x + 2, y + direction * 5)], fill=leaf)
            draw.polygon([(x, y + direction * 1), (x - 2, y + direction * 4),
                          (x + 1, y + direction * 6), (x + 2, y + direction * 3)], fill=leaf_light)
            draw.line((x - 3, y + direction * 4, x - 5, y + direction * 5), fill=leaf_light)

    turnip_cue_cells = [(0, (10, 22)), (1, (28, 1)), (2, (14, 12))]
    for cue_index, (x, y) in turnip_cue_cells:
        growth_x = x - 3 if x > 26 else x
        for stage, atlas_column in [(1, cue_index), (2, cue_index + 3), (3, cue_index + 6)]:
            tile = prop_canvas()
            turnip_growth_cue(tile, growth_x, y, stage)
            atlas.alpha_composite(tile, (atlas_column * TILE_SIZE, 11 * TILE_SIZE))

    # Runtime stock counts select one or two generated berries on each bush.
    berry_placements = {
        1: [(8, 8, False)],
        2: [(0, 8, False), (16, 8, True)],
    }
    for col, count in [(3, 1), (4, 2), (5, 1), (6, 2)]:
        tile = food_cue(berry_icon, berry_placements[count])
        atlas.alpha_composite(tile, (col*32, 7*32))
    # Runtime clover stock counts select one to four generated sprigs; zero clears the tile.
    clover_placements = [
        [(8, 8, False)],
        [(0, 8, False), (16, 8, True)],
        [(0, 0, False), (16, 0, True), (8, 16, False)],
        [(0, 0, False), (16, 0, True), (0, 16, True), (16, 16, False)],
    ]
    for col, placements in zip(range(7, 11), clover_placements):
        tile = food_cue(clover_icon, placements)
        atlas.alpha_composite(tile, (col*32, 7*32))
    # Unread mail cue overlays the mailbox cell.
    mail = prop_canvas(); draw = ImageDraw.Draw(mail)
    draw.ellipse((21,3,28,10), fill="#d65b45")
    draw.point((24,5), fill="#ffe1a5")
    atlas.alpha_composite(mail, (11*32,7*32))

    veteran = old_growth(97)
    atlas.alpha_composite(veteran, (0, 8*32))
    atlas.alpha_composite(veteran.transpose(Image.Transpose.FLIP_LEFT_RIGHT), (3*32, 8*32))
    for index, kind in enumerate(("mushrooms", "lichen", "fern", "moss")):
        atlas.alpha_composite(forest_floor(kind, 810+index), ((6+index)*32, 8*32))
    log = nurse_log()
    atlas.alpha_composite(log, (10*32, 8*32))
    atlas.alpha_composite(log.transpose(Image.Transpose.FLIP_LEFT_RIGHT), (12*32, 8*32))
    for index, kind in enumerate(("mushrooms", "lichen", "fern", "moss")):
        alternative = forest_floor(kind, 910+index).transpose(Image.Transpose.FLIP_LEFT_RIGHT)
        atlas.alpha_composite(alternative, ((6+index)*32, 9*32))
    atlas.alpha_composite(root_tangle(), (14*32, 8*32))
    canopy_light().save(directory / "canopy_light.png")
    atlas.save(directory / "glade_terrain.png")
    bridge_prop().save(directory / "bridge.png")
    resource = [
        '[gd_resource type="TileSet" load_steps=5 format=3]', '',
        '[ext_resource type="Texture2D" path="res://art/glade_terrain.png" id="1"]',
        '[ext_resource type="Texture2D" path="res://art/forest_props.png" id="2"]', '',
        '[sub_resource type="TileSetAtlasSource" id="TileSetAtlasSource_terrain"]',
        'texture = ExtResource("1")', 'texture_region_size = Vector2i(32, 32)',
    ]
    resource.extend(f'{x}:{y}/0 = 0' for y in range(12) for x in range(16))
    resource.extend(['', '[sub_resource type="TileSetAtlasSource" id="TileSetAtlasSource_forest"]',
                     'texture = ExtResource("2")', 'texture_region_size = Vector2i(32, 32)'])
    resource.extend(f'{x}:{y}/0 = 0' for y in range(7) for x in range(15))
    resource.extend(['', '[resource]', 'tile_size = Vector2i(32, 32)',
                     'sources/0 = SubResource("TileSetAtlasSource_terrain")',
                     'sources/1 = SubResource("TileSetAtlasSource_forest")', ''])
    (directory / "glade_terrain.tres").write_text("\n".join(resource), encoding="utf-8")


write_terrain(ROOT / "art")
