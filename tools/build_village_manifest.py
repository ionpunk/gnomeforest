"""Writes art/village/manifest.json, the village sprite catalogue and map placements.

Edit the tables here, run `python tools/build_village_manifest.py`, and commit both files.
The game reads only the JSON. The plan is docs/VILLAGE-PLAN.md. Cells are tile cells (32 px).
Sprite art is optional: art/village/<sprite id>.png replaces the placeholder automatically.
"""
import json
import math
import pathlib

ROOT = pathlib.Path(__file__).resolve().parent.parent
OUT = ROOT / "art" / "village" / "manifest.json"

GROUP_COLORS = {
    "home": "#8b5a2b", "yard": "#d9822b", "commons": "#e6c229", "work": "#c0392b",
    "glade": "#1abc9c", "animal_home": "#4caf50", "animal": "#9b59b6",
    "scenery": "#7f8c8d", "ground": "#3b82c4",
}
# Open, walkable, tree-free ground (tile rects x, y, w, h). Must match the terrain regions.
# Homesteads are spread across the whole map (Kevin, 2026-11-28): each family has its own clearing
# in the forest with real forest between them, joined to the existing trails by lanes. Only Mossback
# (north bank) and Cobblestitch (south bank) share the brook, with the small crossing green between.
# Ashbark sits north between the Birch grove and Rocky Ridge, Quill in Fernlight Grove, Underhill
# south-east beyond the Moonlit Clearing, Burrowes south-west by Dewmeadow.
OPEN_AREAS = {
    "ashbark_yard": [14, -12, 8, 6], "quill_yard": [45, -12, 9, 6], "mossback_yard": [34, -1, 8, 11],
    "crossing_green": [46, 1, 5, 6], "cobblestitch_yard": [47, 10, 9, 6],
    "underhill_yard": [44, 19, 9, 6], "burrowes_yard": [-15, 23, 8, 6],
    "dewmeadow": [-4, 17, 22, 11],
}
# Homesteads outside the Lanternfold brook region (the smoke test expects them in the forest).
FOREST_HOMESTEADS = ["ashbark_yard", "quill_yard", "underhill_yard", "burrowes_yard"]
REGIONS = {"lanternfold": [33, -1, 23, 17], "dewmeadow": [-4, 17, 22, 11]}

CATALOG = {}


def sprite(sprite_id, w, h, group, solid=True, fp=None, kind="prop", walkable=False, note=""):
    footprint = list(fp) if fp else [math.ceil(w / 32), math.ceil(h / 32)]
    CATALOG[sprite_id] = {"size": [w, h], "footprint": footprint, "group": group, "kind": kind,
                          "solid": solid, "walkable": walkable}
    if note:
        CATALOG[sprite_id]["note"] = note


def variants(base, count, *args, **kwargs):
    for index in range(1, count + 1):
        sprite("%s_%d" % (base, index), *args, **kwargs)


# A. Homes
for name in ("ashbark", "quill", "underhill", "burrowes", "cobblestitch"):
    sprite("house_" + name, 96, 96, "home")
sprite("house_mossback", 96, 64, "home")
# B. Workplaces
sprite("post_office", 64, 64, "work")
sprite("schoolroom_stump", 64, 64, "work")
sprite("bakehouse", 64, 64, "work")
variants("market_stall", 2, 64, 32, "work")
sprite("woodshed", 64, 32, "work")
sprite("physic_drying_shed", 64, 64, "work")
sprite("tailor_awning", 64, 32, "work")
sprite("mine_ore_cart", 32, 32, "work")
sprite("ferry_dock", 32, 96, "work", solid=False, walkable=True,
       note="Rotated from 96x32: the dock spans the east-west brook north-south, bank to bank.")
sprite("ferry_punt", 64, 32, "work", solid=False)
# C. Family yard props
sprite("slab_stack", 64, 32, "yard")
sprite("grindstone", 32, 32, "yard")
sprite("pickaxe_rack", 32, 32, "yard")
sprite("pebble_shelf", 32, 32, "yard")
sprite("pebble_cairn", 32, 32, "yard")
sprite("letterbox", 32, 32, "yard")
sprite("sorting_table", 64, 32, "yard")
sprite("pigeon_loft", 32, 64, "yard", fp=(1, 1))
sprite("notice_board", 32, 32, "yard")
sprite("stick_fort", 64, 32, "yard")
sprite("story_stump_ring", 96, 96, "yard", solid=False)
sprite("rocking_chair", 32, 32, "yard")
sprite("pinecone_bowl", 32, 32, "yard")
sprite("bird_feeder", 32, 32, "yard")
sprite("net_rack", 64, 32, "yard")
sprite("crate_stack", 32, 32, "yard")
sprite("mooring_post", 32, 32, "yard")
sprite("knot_board", 32, 32, "yard")
sprite("lookout_bench", 32, 32, "yard")
variants("herb_bed", 3, 64, 32, "yard")
variants("flower_bed", 2, 64, 32, "yard")
sprite("veg_bed", 64, 32, "yard")
sprite("tea_shrub", 32, 32, "yard")
sprite("rain_barrel", 32, 32, "yard")
variants("skep_hive", 2, 32, 32, "yard")
sprite("cold_frame", 64, 32, "yard")
sprite("potting_bench", 32, 32, "yard")
sprite("scarecrow", 32, 64, "yard", fp=(1, 1))
sprite("compost_heap", 32, 32, "yard")
sprite("posy_plot", 32, 32, "yard")
sprite("clothesline", 96, 32, "yard")
variants("dye_vat", 3, 32, 32, "yard")
sprite("spinning_wheel", 32, 32, "yard")
sprite("mannequin", 32, 32, "yard")
sprite("quilt_frame", 96, 64, "yard")
sprite("cat_bed_fabric_pile", 32, 32, "yard", solid=False)
# D. Commons and village furniture
sprite("well", 64, 64, "commons")
sprite("notice_board_commons", 32, 32, "commons")
sprite("water_trough", 64, 32, "commons")
variants("jar_lantern_post", 3, 32, 64, "commons", fp=(1, 1))
for sign in ("glade", "ridge", "brook", "moon"):
    sprite("signpost_" + sign, 32, 32, "commons", solid=False)
# The plan listed 96x32; the brook runs east-west, so the plank bridge runs north-south.
sprite("village_bridge", 32, 96, "commons", solid=False, walkable=True,
       note="Changed from 96x32 in the plan: the bridge crosses a brook that runs east-west.")
sprite("playground_swing", 64, 64, "commons")
sprite("seesaw_log", 64, 32, "commons")
sprite("sandbox", 32, 32, "commons", solid=False)
sprite("hopscotch_stones", 32, 32, "commons", solid=False)
sprite("hide_log", 64, 32, "commons")
for part in ("h", "v", "corner", "gate"):
    sprite("fence_wood_" + part, 32, 32, "commons")
for part in ("h", "v", "corner"):
    sprite("stone_wall_" + part, 32, 32, "commons")
sprite("lamplighter_ladder", 32, 32, "commons")
sprite("hand_cart", 64, 32, "commons")
# E. Glade enrichment
sprite("fire_pit", 96, 64, "glade", solid=False)
sprite("birdbath", 32, 32, "glade", solid=False)
sprite("hammock_pair", 96, 64, "glade", solid=False)
sprite("glade_clothesline", 96, 32, "glade", solid=False)
sprite("glade_rain_barrel", 32, 32, "glade", solid=False)
sprite("glade_woodshed", 64, 32, "glade", solid=False)
variants("stepping_stones", 3, 32, 32, "glade", solid=False)
sprite("pond_dock", 64, 32, "glade", solid=False)
# F. Animal homes and foraging props (never solid: residents rest at them)
sprite("rabbit_burrow", 32, 32, "animal_home", solid=False)
sprite("hedgehog_leaf_den", 32, 32, "animal_home", solid=False)
sprite("frog_lily_hollow", 64, 32, "animal_home", solid=False)
sprite("cat_log_hollow", 64, 32, "animal_home", solid=False)
sprite("fox_thicket_den", 64, 64, "animal_home", solid=False)
sprite("wolf_ridge_cave", 96, 64, "animal_home", solid=False)
sprite("owl_snag_roost", 64, 96, "animal_home", solid=False, fp=(2, 1))
sprite("squirrel_drey", 64, 96, "animal_home", solid=False, fp=(2, 1))
sprite("acorn_cache_stump", 32, 32, "animal_home", solid=False)
sprite("hazel_grove", 96, 64, "animal_home", solid=False)
sprite("deer_lieup_thicket", 96, 64, "animal_home", solid=False)
sprite("salt_lick_rock", 32, 32, "animal_home", solid=False)
sprite("spring_pool", 64, 64, "animal_home", solid=False)
sprite("badger_sett", 96, 64, "animal_home", solid=False)
sprite("worm_patch", 32, 32, "animal_home", solid=False)
sprite("mushroom_ring", 64, 64, "animal_home", solid=False)
sprite("otter_holt", 64, 32, "animal_home", solid=False)
sprite("otter_slide", 32, 32, "animal_home", solid=False)
sprite("duck_nest_island", 64, 64, "animal_home", solid=False)
sprite("heron_perch", 32, 64, "animal_home", solid=False, fp=(1, 1))
variants("mouse_hole", 2, 32, 32, "animal_home", solid=False)
sprite("woodpecker_snag", 32, 96, "animal_home", solid=False, fp=(1, 1))
sprite("wild_hive", 32, 32, "animal_home", solid=False)
sprite("insect_log", 64, 32, "animal_home", solid=False)
sprite("riffle_tile", 32, 32, "animal_home", solid=False)
# G. New animal sprites (animal-sheet tool, not placed on the map)
for animal, size in (("squirrel", (32, 32)), ("deer_doe", (32, 32)), ("deer_fawn", (32, 32)),
                     ("badger", (32, 32)), ("otter", (32, 32)), ("duck", (32, 32)),
                     ("duckling", (16, 16)), ("heron", (32, 48)), ("field_mouse", (16, 16)),
                     ("woodpecker", (16, 16))):
    sprite(animal, size[0], size[1], "animal", solid=False, kind="animal")
# I. Scenery and points of interest
sprite("fairy_ring", 64, 64, "scenery", solid=False)
sprite("hollow_trunk", 64, 64, "scenery", solid=False)
sprite("standing_stone", 32, 64, "scenery", fp=(1, 1))
sprite("ruined_footbridge", 96, 32, "scenery", solid=False)
sprite("brook_bottle", 16, 16, "scenery", solid=False, fp=(1, 1))
sprite("redwood_rootfall", 192, 128, "scenery", solid=False, fp=(6, 1))
sprite("singing_vein_seam", 64, 32, "scenery", solid=False)
sprite("old_well", 64, 64, "scenery", solid=False)
variants("fallen_log", 3, 64, 32, "scenery", solid=False)
variants("boulder_mossy", 2, 32, 32, "scenery")
sprite("boulder_mossy_3", 64, 64, "scenery")
variants("reed_cluster", 3, 32, 32, "scenery", solid=False)
variants("lily_pads", 3, 32, 32, "scenery", solid=False)
variants("fern_patch", 3, 32, 32, "scenery", solid=False)
variants("wildflower_patch", 4, 32, 32, "scenery", solid=False)
variants("stump_small", 3, 32, 32, "scenery", solid=False)
# J. Ground tiles (not placed; ground art is a later terrain task)
for tile in ("paving_ridge_stone", "dirt_yard", "plank_deck", "gravel_bank", "meadow_flowers",
             "deep_meadow_grass", "tilled_garden", "mud_bank", "shore_edge_brook"):
    sprite(tile, 32, 32, "ground", solid=False, kind="tile")


# ---- Map ----
def line(x0, y0, x1, y1):
    cells = []
    x, y = x0, y0
    step_x = (x1 > x0) - (x1 < x0)
    step_y = (y1 > y0) - (y1 < y0)
    while (x, y) != (x1, y1):
        cells.append([x, y])
        if x != x1:
            x += step_x
        else:
            y += step_y
    cells.append([x1, y1])
    return cells


# Lanes are routes painted as trail tiles and walkable. Doors sit on lanes.
LANES = [
    line(29, 4, 33, 4),                                                           # glade link
    line(32, 4, 32, -4),                                                          # ridge track
    line(32, 4, 32, 12) + line(32, 12, 33, 12)[1:],                               # trunk south
    line(21, -6, 21, -4), line(22, -6, 26, -6),                                   # Ashbark to trail and mine
    line(47, -5, 47, -8),                                                         # Quill door to the east trail
    line(52, -4, 52, 6),                                                          # east trail to the brook
    line(32, 2, 38, 2) + line(38, 2, 38, 8)[1:],                                  # Mossback and dock
    line(38, 6, 52, 6),                                                           # north bank path
    line(48, 4, 48, 6),                                                           # crossing green
    line(43, 6, 43, 13),                                                          # bridge and green
    line(33, 13, 54, 13),                                                         # south path
    line(33, 12, 33, 16) + line(33, 16, 28, 16)[1:] + line(28, 16, 28, 17)[1:],   # moonlit trail
    line(44, 14, 44, 18),                                                         # Underhill, south-east
    line(10, 15, 10, 18),                                                         # Dewmeadow trail
    line(-7, 26, -4, 26),                                                         # Burrowes to Dewmeadow
]
WATER = [[x, 8] for x in range(33, 56)]

PLACEMENTS = []


def place(sprite_id, x, y):
    PLACEMENTS.append({"sprite": sprite_id, "cell": [x, y], "name": "%s@%d,%d" % (sprite_id, x, y)})


ASHBARK = (
    ("house_ashbark", 36, -11), ("pebble_shelf", 35, -9), ("pebble_cairn", 35, -11),
    ("grindstone", 39, -10), ("slab_stack", 39, -9), ("pickaxe_rack", 40, -11),
    ("mine_ore_cart", 41, -8), ("woodshed", 34, -10), ("stick_fort", 34, -8),
)
QUILL = (
    ("house_quill", 46, -11), ("post_office", 50, -11), ("letterbox", 49, -9),
    ("sorting_table", 50, -8), ("notice_board", 52, -9), ("pigeon_loft", 45, -10),
    ("bird_feeder", 45, -8), ("redwood_rootfall", 43, -13),
)
MOSSBACK = (
    ("house_mossback", 36, 0), ("crate_stack", 35, 3), ("net_rack", 35, 4),
    ("knot_board", 39, 3), ("lookout_bench", 40, 5), ("mooring_post", 40, 7),
    ("ferry_dock", 38, 7), ("ferry_punt", 40, 8), ("brook_bottle", 36, 7),
    ("riffle_tile", 35, 8),
)
UNDERHILL = (
    ("house_underhill", 47, 1), ("schoolroom_stump", 50, 1), ("rocking_chair", 50, 3),
    ("pinecone_bowl", 49, 4), ("sandbox", 50, 4), ("hopscotch_stones", 51, 4),
    ("playground_swing", 46, 4), ("seesaw_log", 49, 5), ("hide_log", 53, 5),
    ("story_stump_ring", 53, 2),
)
BURROWES = (
    ("house_burrowes", 35, 10), ("skep_hive_1", 34, 10), ("skep_hive_2", 34, 11),
    ("tea_shrub", 34, 12), ("physic_drying_shed", 38, 10), ("cold_frame", 38, 12),
    ("potting_bench", 40, 10), ("bakehouse", 40, 11), ("rain_barrel", 41, 10),
    ("herb_bed_1", 34, 14), ("herb_bed_2", 36, 14), ("herb_bed_3", 38, 14),
    ("flower_bed_1", 34, 15), ("flower_bed_2", 36, 15), ("veg_bed", 38, 15),
    ("scarecrow", 40, 14), ("posy_plot", 41, 14), ("compost_heap", 40, 15),
)
CROSSING = (
    ("well", 44, 10), ("notice_board_commons", 42, 11), ("water_trough", 44, 12),
    ("lamplighter_ladder", 46, 11), ("mouse_hole_1", 46, 9),
)
COBBLESTITCH = (
    ("house_cobblestitch", 49, 10), ("spinning_wheel", 47, 10), ("mannequin", 48, 10),
    ("tailor_awning", 47, 11), ("clothesline", 52, 10), ("dye_vat_1", 52, 11),
    ("dye_vat_2", 53, 11), ("dye_vat_3", 54, 11), ("cat_bed_fabric_pile", 55, 11),
    ("quilt_frame", 52, 14), ("hand_cart", 49, 14), ("market_stall_1", 47, 14),
    ("market_stall_2", 47, 15),
)
PATHS = (
    ("village_bridge", 43, 7), ("jar_lantern_post_1", 36, -7), ("jar_lantern_post_2", 45, -4),
    ("jar_lantern_post_3", 41, 7), ("jar_lantern_post_1", 45, 7), ("jar_lantern_post_2", 42, 14),
    ("jar_lantern_post_3", 51, 14), ("signpost_glade", 33, 5), ("signpost_ridge", 33, -5),
    ("signpost_brook", 54, 7), ("signpost_moon", 32, 13),
)
# Non-solid: the glade is dense and the garden is due a rebuild.
GLADE = (
    ("glade_rain_barrel", 11, 1), ("glade_woodshed", 9, -2), ("birdbath", 6, 8),
    ("fire_pit", 8, 8), ("stepping_stones_1", 5, 7), ("hammock_pair", 12, -1),
    ("glade_clothesline", 12, 4), ("pond_dock", 28, 3),
)
# Existing residents at their landmark cells, then new species.
HABITATS = (
    ("rabbit_burrow", 3, 7), ("frog_lily_hollow", 18, 13), ("cat_log_hollow", 11, -5),
    ("fox_thicket_den", -13, 15), ("wolf_ridge_cave", 31, -7), ("owl_snag_roost", -15, 3),
    ("squirrel_drey", -10, 4), ("acorn_cache_stump", -8, 5), ("hazel_grove", -9, 6),
    ("deer_lieup_thicket", 4, 23), ("salt_lick_rock", 11, 21), ("spring_pool", 13, 24),
    ("badger_sett", 19, 21), ("worm_patch", 18, 23), ("mushroom_ring", 17, 19),
    ("otter_holt", 24, -1), ("otter_slide", 26, -1), ("duck_nest_island", 27, 1),
    ("heron_perch", 16, 12), ("mouse_hole_2", 8, 13), ("woodpecker_snag", 45, -7),
    ("wild_hive", 10, 12), ("insect_log", 15, 13),
)
SCENERY = (
    ("fairy_ring", 7, 11), ("hollow_trunk", -9, -5), ("standing_stone", 54, -9),
    ("singing_vein_seam", 40, -12), ("old_well", -9, 1),
    ("wildflower_patch_1", 6, 19), ("wildflower_patch_2", 9, 26), ("fallen_log_1", 0, 21),
    ("boulder_mossy_1", 14, 19), ("fern_patch_1", 1, 25), ("reed_cluster_1", 29, 2),
)


def shifted(table, dx, dy):
    """The yard tables keep their original relative layout; whole homesteads move as a block."""
    return tuple((sprite_id, x + dx, y + dy) for sprite_id, x, y in table)


ASHBARK = shifted(ASHBARK, -20, 0)
UNDERHILL = shifted(UNDERHILL, -2, 18)
BURROWES = shifted(BURROWES, -49, 13)
CROSSING = shifted(CROSSING, 4, -9)

for table in (ASHBARK, QUILL, MOSSBACK, UNDERHILL, BURROWES, CROSSING, COBBLESTITCH, PATHS,
              GLADE, HABITATS, SCENERY):
    for entry in table:
        place(*entry)

# Door and gathering cells on lanes or open ground (smoke tests and later goals use them).
LANDMARKS = {
    "ashbark_door": [17, -8], "stone_yard": [19, -8], "quill_door": [47, -8],
    "post_office_counter": [50, -7], "underhill_door": [46, 22], "story_ring": [51, 19],
    "mossback_door": [37, 2], "ferry_landing": [38, 8], "burrowes_door": [-13, 26],
    "physic_garden": [-12, 26], "bakehouse_door": [-9, 26], "village_green": [47, 5],
    "well": [47, 4], "school_door": [49, 21], "tailor_shop": [48, 13],
    "cobblestitch_door": [50, 13], "dye_yard": [53, 13], "playground": [44, 21],
    "bridge_north": [43, 6], "bridge_south": [43, 10], "village_west_gate": [33, 4],
    "village_south_gate": [33, 13], "dewmeadow": [8, 21], "deer_lieup": [5, 22],
}


def footprint_cells(item):
    entry = CATALOG[item["sprite"]]
    fw, fh = entry["footprint"]
    return [(item["cell"][0] + dx, item["cell"][1] + dy) for dx in range(fw) for dy in range(fh)]


def check():
    errors = []
    taken = {}
    for item in PLACEMENTS:
        if item["sprite"] not in CATALOG:
            errors.append("unknown sprite " + item["sprite"])
            continue
        for cell in footprint_cells(item):
            if cell in taken:
                errors.append("%s overlaps %s at %s" % (item["name"], taken[cell], cell))
            taken[cell] = item["name"]
    lane_cells = {tuple(c) for lane in LANES for c in lane}
    water_cells = {tuple(c) for c in WATER}
    by_name = {item["name"]: item for item in PLACEMENTS}
    for item in PLACEMENTS:
        entry = CATALOG[item["sprite"]]
        for cell in footprint_cells(item):
            if cell in lane_cells and entry["solid"]:
                errors.append("%s blocks lane at %s" % (item["name"], cell))
            if cell in water_cells and not entry["walkable"] and entry["solid"]:
                errors.append("%s sits in water at %s" % (item["name"], cell))
    # Glade ground that props must leave clear (2026-12-01): the garden soil, the root-fall, the
    # commons terrace and the pasture (tile rects x, y, w, h, as in glade_terrain.gd).
    keep_clear = {"garden soil": (6, 2, 4, 6), "root-fall": (-3, -3, 6, 4), "commons terrace": (3, 1, 5, 2),
                  "pasture": (-2, -6, 5, 3)}
    for item in PLACEMENTS:
        for cell in footprint_cells(item):
            for area, (ax, ay, aw, ah) in keep_clear.items():
                if ax <= cell[0] < ax + aw and ay <= cell[1] < ay + ah:
                    errors.append("%s sits on the %s at %s" % (item["name"], area, cell))
    for name, cell in LANDMARKS.items():
        owner = taken.get(tuple(cell))
        if owner and CATALOG[by_name[owner]["sprite"]]["solid"]:
            errors.append("landmark %s inside %s" % (name, owner))
    return errors


if __name__ == "__main__":
    problems = check()
    for problem in problems:
        print("PROBLEM:", problem)
    manifest = {
        "version": 1,
        "note": "Generated by tools/build_village_manifest.py. See docs/VILLAGE-PLAN.md.",
        "group_colors": GROUP_COLORS,
        "open_areas": OPEN_AREAS,
        "forest_homesteads": FOREST_HOMESTEADS,
        "regions": REGIONS,
        "lanes": LANES,
        "water": WATER,
        "landmarks": LANDMARKS,
        "sprites": CATALOG,
        "placements": PLACEMENTS,
    }
    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_text(json.dumps(manifest, indent=1) + "\n", encoding="utf-8", newline="\n")
    print("wrote", OUT, "sprites:", len(CATALOG), "placements:", len(PLACEMENTS))
    raise SystemExit(1 if problems else 0)


def preview(x0=30, y0=-13, x1=57, y1=17):
    grid = {}
    for a in OPEN_AREAS.values():
        for x in range(a[0], a[0] + a[2]):
            for y in range(a[1], a[1] + a[3]):
                grid[(x, y)] = "."
    for lane in LANES:
        for c in lane:
            grid[tuple(c)] = "="
    for c in WATER:
        grid[tuple(c)] = "~"
    for item in PLACEMENTS:
        ch = item["sprite"][0].upper() if CATALOG[item["sprite"]]["solid"] else item["sprite"][0]
        for c in footprint_cells(item):
            grid[c] = ch
    for name, c in LANDMARKS.items():
        grid[tuple(c)] = "*"
    for y in range(y0, y1):
        print("%3d " % y + "".join(grid.get((x, y), " ") for x in range(x0, x1)))
