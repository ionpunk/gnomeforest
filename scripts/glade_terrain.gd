extends Node2D

const TILE_SIZE := 32
const BOUNDS := Rect2i(-16, -13, 72, 42)
const POND_CLEARING := Rect2i(21, -2, 10, 8)
const WORLD_BOUNDS := Rect2(BOUNDS.position * TILE_SIZE, BOUNDS.size * TILE_SIZE)
const GARDEN_NAVIGATION_BLOCKER := Rect2(215, 75, 91, 39)
const SCENERY_NAVIGATION_CLEARANCE := 8.0
const SHADOW_PILOT_TREE := Vector2i(-6, -4)
const SHADOW_PILOT_FOOT := Vector2(48, 84)
const TILE_SET := preload("res://art/glade_terrain.tres")
const FOREST_PROPS_ATLAS := preload("res://art/forest_props.png")
const ROOT_NOOK_TEXTURE := preload("res://art/root_den.png")
const MOVABLE_ITEM_TEXTURE_REGIONS := {
	"forest_pebble": Rect2(Vector2(64, 192), Vector2(32, 32))
}
const ROUTE_PROPS := preload("res://scripts/glade_route_props.gd")
const VILLAGE := preload("res://scripts/glade_village.gd")
const PROP_FEEDBACK := preload("res://scripts/glade_prop_feedback.gd")
const POND := preload("res://scripts/glade_pond.gd")
const WATER := preload("res://scripts/glade_water.gd")
const WATER_LAYER := preload("res://scripts/glade_water_layer.gd")
const TALL_GRASS := preload("res://scripts/tall_grass.gd")
const RESIDENT_TRACE_LAYER := preload("res://scripts/resident_trace_layer.gd")
const DAYLIGHT_CAST_LAYER := preload("res://scripts/daylight_cast_layer.gd")
const WEST_TRAIL := [
	Vector2i(5, 5), Vector2i(4, 5), Vector2i(3, 5), Vector2i(2, 5),
	Vector2i(1, 5), Vector2i(0, 5), Vector2i(0, 6), Vector2i(-1, 6),
	Vector2i(-2, 6), Vector2i(-2, 7), Vector2i(-3, 7), Vector2i(-4, 7),
	Vector2i(-5, 7), Vector2i(-6, 7), Vector2i(-7, 7),
]
const TRAILS := [
	[Vector2i(4, 3), Vector2i(4, 4), Vector2i(5, 4), Vector2i(5, 5),
		Vector2i(5, 6), Vector2i(5, 7), Vector2i(5, 8), Vector2i(4, 8), Vector2i(4, 9),
		Vector2i(4, 10), Vector2i(3, 10), Vector2i(3, 11), Vector2i(3, 12),
		Vector2i(2, 12), Vector2i(2, 13), Vector2i(2, 14), Vector2i(2, 15)],
	[Vector2i(5, 4), Vector2i(6, 4), Vector2i(7, 4), Vector2i(7, 3)],
	[Vector2i(5, 5), Vector2i(6, 5), Vector2i(7, 5), Vector2i(8, 5),
		Vector2i(9, 5), Vector2i(9, 4), Vector2i(10, 4)],
	[Vector2i(5, 7), Vector2i(6, 7), Vector2i(7, 7), Vector2i(8, 7),
		Vector2i(8, 6), Vector2i(9, 6)],
	WEST_TRAIL,
]
const BROOK := [
	Vector2i(19, -2), Vector2i(18, -2), Vector2i(17, -2), Vector2i(17, -1),
	Vector2i(17, 0), Vector2i(16, 0), Vector2i(15, 0), Vector2i(15, 1),
	Vector2i(14, 1), Vector2i(14, 2), Vector2i(13, 2), Vector2i(12, 2),
	Vector2i(12, 3), Vector2i(11, 3), Vector2i(11, 4), Vector2i(11, 5),
	Vector2i(11, 6), Vector2i(11, 7), Vector2i(11, 8), Vector2i(11, 9),
	Vector2i(11, 10), Vector2i(12, 10), Vector2i(12, 11), Vector2i(12, 12),
	Vector2i(13, 12), Vector2i(13, 13), Vector2i(13, 14), Vector2i(13, 15),
]
const BRIDGE_CELL := Vector2i(11, 6)
const EAST_TRAIL := [
	Vector2i(10, 4), Vector2i(10, 5), Vector2i(10, 6), BRIDGE_CELL,
	Vector2i(12, 6), Vector2i(13, 6), Vector2i(14, 6), Vector2i(15, 6), Vector2i(16, 6),
]
const POND_TRAIL := [
	Vector2i(16, 6), Vector2i(17, 6), Vector2i(18, 6), Vector2i(19, 6),
	Vector2i(20, 6), Vector2i(20, 5), Vector2i(20, 4), Vector2i(21, 4),
]
const POND_BANK_TRAIL := [
	Vector2i(20, 6), Vector2i(21, 6), Vector2i(22, 6), Vector2i(23, 6),
	Vector2i(24, 6), Vector2i(25, 6), Vector2i(25, 5), Vector2i(26, 5),
	Vector2i(27, 5), Vector2i(28, 5), Vector2i(29, 5), Vector2i(29, 4),
]
const BIRCH_TRAIL := [
	Vector2i(6, 4), Vector2i(6, 3), Vector2i(6, 2), Vector2i(6, 1), Vector2i(7, 1),
	Vector2i(7, 0), Vector2i(8, 0), Vector2i(9, 0), Vector2i(9, -1), Vector2i(10, -1),
	Vector2i(10, -2), Vector2i(11, -2), Vector2i(11, -3), Vector2i(12, -3),
]
const BIRCH_SHELTER_TRAIL := [Vector2i(11, -3), Vector2i(11, -4), Vector2i(11, -5)]
const DEEP_FOREST_TRAIL := [
	Vector2i(-7, 7), Vector2i(-8, 7), Vector2i(-9, 7), Vector2i(-10, 7), Vector2i(-10, 6),
	Vector2i(-11, 6), Vector2i(-11, 5), Vector2i(-12, 5), Vector2i(-12, 4),
	Vector2i(-13, 4), Vector2i(-13, 3), Vector2i(-14, 3),
]
const BERRY_THICKET_BOUNDS := Rect2i(-16, 13, 10, 10)
const BERRY_THICKET_GROUND_BOUNDS := Rect2i(-16, 11, 10, 14)
const BERRY_THICKET_MAIN_TRAIL := [
	Vector2i(-6, 7), Vector2i(-6, 8), Vector2i(-6, 9), Vector2i(-6, 10),
	Vector2i(-7, 10), Vector2i(-8, 10), Vector2i(-9, 10), Vector2i(-10, 10),
	Vector2i(-11, 10), Vector2i(-11, 11), Vector2i(-12, 11), Vector2i(-12, 12), Vector2i(-13, 12),
	Vector2i(-13, 13), Vector2i(-14, 13), Vector2i(-14, 14), Vector2i(-14, 15),
	Vector2i(-14, 16), Vector2i(-13, 16), Vector2i(-12, 16),
]
const BERRY_THICKET_SPUR := [
	Vector2i(-12, 11), Vector2i(-11, 11), Vector2i(-10, 11), Vector2i(-10, 12),
	Vector2i(-9, 12), Vector2i(-9, 13), Vector2i(-9, 14), Vector2i(-9, 15),
	Vector2i(-10, 15), Vector2i(-10, 16), Vector2i(-11, 16), Vector2i(-12, 16),
]
const BERRY_THICKET_TRAILS := [BERRY_THICKET_MAIN_TRAIL, BERRY_THICKET_SPUR]
const BERRY_THICKET_LANDMARK := Vector2(-12 * TILE_SIZE + 16, 16 * TILE_SIZE + 16)
const ROCKY_RIDGE_BOUNDS := Rect2i(26, -12, 13, 10)
const ROCKY_RIDGE_GROUND_BOUNDS := Rect2i(24, -13, 16, 12)
const ROCKY_RIDGE_MAIN_TRAIL := [
	Vector2i(20, 4), Vector2i(20, 3), Vector2i(20, 2), Vector2i(20, 1), Vector2i(20, 0),
	Vector2i(20, -1), Vector2i(20, -2), Vector2i(20, -3), Vector2i(21, -3), Vector2i(22, -3),
	Vector2i(23, -3), Vector2i(24, -3), Vector2i(25, -3), Vector2i(26, -3), Vector2i(27, -3),
	Vector2i(28, -3), Vector2i(29, -3), Vector2i(30, -3), Vector2i(31, -3), Vector2i(31, -4),
	Vector2i(32, -4), Vector2i(32, -5), Vector2i(32, -6), Vector2i(33, -6), Vector2i(33, -7),
	Vector2i(33, -8),
]
const ROCKY_RIDGE_SPUR := [
	Vector2i(27, -3), Vector2i(27, -4), Vector2i(27, -5), Vector2i(27, -6),
	Vector2i(28, -6), Vector2i(29, -6), Vector2i(30, -6), Vector2i(31, -6), Vector2i(32, -6),
]
const ROCKY_RIDGE_TRAILS := [ROCKY_RIDGE_MAIN_TRAIL, ROCKY_RIDGE_SPUR]
const ROCKY_RIDGE_LANDMARK := Vector2(33 * TILE_SIZE + 16, -8 * TILE_SIZE + 16)
const MINE_TRAIL := [
	Vector2i(29, -6), Vector2i(29, -7), Vector2i(29, -8), Vector2i(30, -8), Vector2i(30, -9),
]
const MINE_LANDMARK := Vector2(30 * TILE_SIZE + 16, -9 * TILE_SIZE + 16)
const MINE_TIMBER_ORIGIN := Vector2i(31, -10)
const MINE_STONES := {
	Vector2i(28, -9): 14, Vector2i(31, -9): 13,
}
const ROCKY_RIDGE_STONES := {
	Vector2i(29, -10): 12, Vector2i(30, -10): 14, Vector2i(35, -10): 13,
	Vector2i(36, -10): 14, Vector2i(36, -7): 12, Vector2i(28, -7): 13,
	Vector2i(32, -8): 12, Vector2i(33, -9): 14, Vector2i(34, -8): 13,
}
const ROCKY_RIDGE_NOISE_SEED := 63917
const ROCKY_RIDGE_TINT := Color(0.82, 0.87, 0.90)
const MOONLIT_CLEARING_BOUNDS := Rect2i(20, 16, 16, 12)
const MOONLIT_CLEARING_GROUND_BOUNDS := Rect2i(18, 14, 20, 15)
const MOONLIT_CLEARING_OPEN_AREA := Rect2i(25, 20, 9, 8)
const MOONLIT_CLEARING_MAIN_TRAIL := [
	Vector2i(18, 13), Vector2i(19, 13), Vector2i(20, 13), Vector2i(20, 14), Vector2i(20, 15),
	Vector2i(20, 16), Vector2i(21, 16), Vector2i(22, 16), Vector2i(23, 16), Vector2i(24, 16),
	Vector2i(25, 16), Vector2i(26, 16), Vector2i(26, 17), Vector2i(27, 17), Vector2i(28, 17),
	Vector2i(28, 18), Vector2i(28, 19), Vector2i(29, 19), Vector2i(29, 20), Vector2i(29, 21),
	Vector2i(29, 22), Vector2i(29, 23), Vector2i(29, 24),
]
const MOONLIT_CLEARING_SPUR := [
	Vector2i(24, 16), Vector2i(24, 17), Vector2i(24, 18), Vector2i(24, 19),
	Vector2i(25, 19), Vector2i(26, 19), Vector2i(27, 19), Vector2i(28, 19),
]
const MOONLIT_CLEARING_TRAILS := [MOONLIT_CLEARING_MAIN_TRAIL, MOONLIT_CLEARING_SPUR]
const MOONLIT_CLEARING_LANDMARK := Vector2(29 * TILE_SIZE + 16, 24 * TILE_SIZE + 16)
const MOONLIT_CLEARING_STONES := {
	Vector2i(22, 18): 12, Vector2i(23, 18): 14, Vector2i(32, 18): 13,
	Vector2i(33, 20): 14, Vector2i(22, 24): 12, Vector2i(34, 24): 13,
	Vector2i(28, 23): 12, Vector2i(30, 23): 14, Vector2i(28, 25): 13, Vector2i(30, 25): 12,
}
const MOONLIT_CLEARING_NOISE_SEED := 91673
const MOONLIT_CLEARING_TINT := Color(1.12, 1.17, 1.30)
const FERNLIGHT_GROVE_BOUNDS := Rect2i(37, -12, 19, 11)
const FERNLIGHT_GROVE_TRAIL := [
	Vector2i(33, -6), Vector2i(34, -6), Vector2i(35, -6), Vector2i(36, -6),
	Vector2i(37, -6), Vector2i(38, -6), Vector2i(39, -6), Vector2i(40, -6),
	Vector2i(41, -6), Vector2i(42, -6), Vector2i(43, -6), Vector2i(44, -6),
	Vector2i(45, -6), Vector2i(46, -6), Vector2i(46, -5), Vector2i(47, -5),
	Vector2i(48, -5), Vector2i(49, -5), Vector2i(50, -5), Vector2i(51, -5),
	Vector2i(52, -5), Vector2i(52, -4), Vector2i(53, -4), Vector2i(54, -4),
]
const FERNLIGHT_GROVE_PROPS := {
	Vector2i(42, -3): Vector2i(8, 6), Vector2i(46, -3): Vector2i(9, 6),
	Vector2i(50, -3): Vector2i(3, 6), Vector2i(44, -2): Vector2i(1, 6),
	Vector2i(54, -2): Vector2i(8, 6),
}
const MUSHROOM_HOLLOW_BOUNDS := Rect2i(-16, -11, 10, 9)
const MUSHROOM_HOLLOW_MAIN_TRAIL := [
	Vector2i(-14, 3), Vector2i(-14, 2), Vector2i(-15, 2), Vector2i(-15, 1),
	Vector2i(-15, 0), Vector2i(-14, 0), Vector2i(-14, -1), Vector2i(-14, -2),
	Vector2i(-14, -3), Vector2i(-13, -3), Vector2i(-13, -4), Vector2i(-12, -4),
	Vector2i(-11, -4), Vector2i(-11, -5), Vector2i(-10, -5), Vector2i(-10, -6),
	Vector2i(-10, -7), Vector2i(-11, -7), Vector2i(-12, -7),
]
const MUSHROOM_HOLLOW_SPUR := [
	Vector2i(-12, -4), Vector2i(-12, -5), Vector2i(-13, -5), Vector2i(-13, -6),
	Vector2i(-14, -6), Vector2i(-14, -7), Vector2i(-14, -8), Vector2i(-13, -8),
	Vector2i(-12, -8), Vector2i(-11, -8), Vector2i(-11, -7), Vector2i(-12, -7),
]
const MUSHROOM_HOLLOW_TRAILS := [MUSHROOM_HOLLOW_MAIN_TRAIL, MUSHROOM_HOLLOW_SPUR]
const MUSHROOM_HOLLOW_LANDMARK := Vector2(-12 * TILE_SIZE + 16, -7 * TILE_SIZE + 16)
const FLOWER_TRAIL := [
	Vector2i(4, 9), Vector2i(5, 9), Vector2i(5, 10), Vector2i(6, 10), Vector2i(6, 11),
	Vector2i(7, 11), Vector2i(7, 12), Vector2i(8, 12), Vector2i(8, 13), Vector2i(9, 13),
	Vector2i(9, 14), Vector2i(10, 14), Vector2i(10, 15),
]
const MARSH_TRAIL := [
	Vector2i(13, 6), Vector2i(13, 7), Vector2i(13, 8), Vector2i(14, 8),
	Vector2i(14, 9), Vector2i(15, 9), Vector2i(15, 10),
	Vector2i(16, 10), Vector2i(16, 11), Vector2i(17, 11), Vector2i(17, 12),
	Vector2i(18, 12), Vector2i(18, 13),
]
const EXTRA_TRAILS := [POND_TRAIL, POND_BANK_TRAIL, BIRCH_TRAIL, BIRCH_SHELTER_TRAIL, DEEP_FOREST_TRAIL,
	MUSHROOM_HOLLOW_MAIN_TRAIL, MUSHROOM_HOLLOW_SPUR, BERRY_THICKET_MAIN_TRAIL,
	BERRY_THICKET_SPUR, ROCKY_RIDGE_MAIN_TRAIL, ROCKY_RIDGE_SPUR, MINE_TRAIL, FLOWER_TRAIL,
	MARSH_TRAIL, MOONLIT_CLEARING_MAIN_TRAIL, MOONLIT_CLEARING_SPUR, FERNLIGHT_GROVE_TRAIL, PASTURE_TRAIL]
# The short-grass pasture beside the root-fall commons (Kevin 2026-11-30, for Woolly and Daisy) and
# the path from it into the old clearing.
const PASTURE_RECT := Rect2i(-2, -6, 5, 3)
const PASTURE_TRAIL := [
	Vector2i(3, -4), Vector2i(4, -4), Vector2i(5, -4), Vector2i(6, -4), Vector2i(6, -3), Vector2i(6, -2),
	Vector2i(6, -1), Vector2i(6, 0), Vector2i(7, 0), Vector2i(8, 0),
]
# Every walking route as [cells, minor]. Minor routes are the less travelled spurs into the regions:
# drawn thinner and more blended into the forest (tools/forest_floor/bake_paths.gd, Kevin 2026-11-30).
static func path_routes() -> Array:
	var routes: Array = []
	for route: Array in TRAILS:
		routes.append([route, false])
	routes.append([EAST_TRAIL, false])
	for route: Array in EXTRA_TRAILS:
		routes.append([route, route != POND_TRAIL])
	for route: Array in VILLAGE.lane_routes():
		# Lanternfold's lanes are busy; the meadow-habitat lanes outside it are quiet spurs.
		var in_village := false
		for cell: Vector2i in route:
			in_village = in_village or LANTERNFOLD_BOUNDS.has_point(cell)
		routes.append([route, not in_village])
	return routes

const DEEP_FOREST_BOUNDS := Rect2i(-15, 1, 9, 8)
const REGIONS := [
	{"id":"lanternfold", "name":"Lanternfold", "bounds":LANTERNFOLD_BOUNDS, "color":Color("#c98f4a"),
		"rect":true},
	{"id":"glade", "name":"Glade", "bounds":Rect2i(1, 0, 10, 10), "color":Color("#c7ae72")},
	{"id":"deep_forest", "name":"Deep forest", "bounds":DEEP_FOREST_BOUNDS, "color":Color("#355544")},
	{"id":"mushroom_hollow", "name":"Mushroom Hollow", "bounds":MUSHROOM_HOLLOW_BOUNDS, "color":Color("#80664f")},
	{"id":"berry_thicket", "name":"Berry Thicket", "bounds":BERRY_THICKET_BOUNDS, "color":Color("#8d5f63")},
	{"id":"rocky_ridge", "name":"Rocky Ridge", "bounds":ROCKY_RIDGE_BOUNDS, "color":Color("#7b8992")},
	{"id":"moonlit_clearing", "name":"Moonlit Clearing", "bounds":MOONLIT_CLEARING_BOUNDS, "color":Color("#8799b8")},
	{"id":"birch_grove", "name":"Birch grove", "bounds":Rect2i(1, -10, 12, 8), "color":Color("#a5ae73")},
	{"id":"flower_opening", "name":"Flower opening", "bounds":Rect2i(4, 9, 12, 7), "color":Color("#e5c873")},
	{"id":"fern_marsh", "name":"Fern marsh", "bounds":Rect2i(12, 8, 10, 9), "color":Color("#59836d")},
	{"id":"pond", "name":"Pond", "bounds":POND_CLEARING, "color":Color("#498d9a")},
	{"id":"fernlight_grove", "name":"Fernlight Grove", "bounds":FERNLIGHT_GROVE_BOUNDS,
		"color":Color("#8fa77b")},
	{"id":"dewmeadow", "name":"Dewmeadow", "bounds":DEWMEADOW_BOUNDS, "color":Color("#9fbf7a"),
		"rect":true},
]
const LANTERNFOLD_BOUNDS := Rect2i(33, -1, 23, 17)
const DEWMEADOW_BOUNDS := Rect2i(-4, 17, 22, 11)
const DIRECTIONS := [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]

# Centers and radii are in tile units. Ground palettes share the woodland grass texture.
# Prop row 6 uses the local forest atlas. Rows 8–9 use the authored terrain atlas.
const DEEP_FOREST_POCKETS := [
	{"name": "Mushroom hollow", "center": Vector2(-13.6, 4.9), "radii": Vector2(2.3, 2.5),
		"tint": Color(1.45, 1.09, 0.83), "floor_column": 9, "props": {
			Vector2i(-15, 3): Vector2i(5, 6), Vector2i(-14, 4): Vector2i(4, 6),
			Vector2i(-15, 5): Vector2i(6, 8), Vector2i(-14, 5): Vector2i(6, 6),
			Vector2i(-13, 6): Vector2i(1, 6),
		}},
	{"name": "Fern bank", "center": Vector2(-10.0, 4.6), "radii": Vector2(2.6, 2.2),
		"tint": Color(0.96, 1.28, 0.96), "floor_column": 8, "props": {
			Vector2i(-12, 3): Vector2i(3, 6), Vector2i(-11, 3): Vector2i(8, 9),
			Vector2i(-11, 4): Vector2i(9, 6), Vector2i(-10, 4): Vector2i(3, 6),
			Vector2i(-9, 5): Vector2i(9, 8),
		}},
	{"name": "Lichen rise", "center": Vector2(-9.8, 8.1), "radii": Vector2(3.1, 2.1),
		"tint": Color(1.00, 1.10, 1.38), "floor_column": 7, "props": {
			Vector2i(-11, 7): Vector2i(7, 8), Vector2i(-11, 8): Vector2i(7, 9),
			Vector2i(-10, 8): Vector2i(12, 6), Vector2i(-8, 8): Vector2i(2, 6),
			Vector2i(-9, 9): Vector2i(13, 6),
		}},
]
const MUSHROOM_HOLLOW_PROPS := {
	Vector2i(-15, -9): Vector2i(0, 6), Vector2i(-15, -6): Vector2i(1, 6),
	Vector2i(-10, -9): Vector2i(6, 6), Vector2i(-9, -6): Vector2i(0, 6),
	Vector2i(-10, -4): Vector2i(1, 6),
}
const MUSHROOM_HOLLOW_LOG := Vector2i(-13, -10)
const BERRY_THICKET_BUSHES := {
	Vector2i(-15, 14): Vector2i(3, 6), Vector2i(-15, 16): Vector2i(4, 6),
	Vector2i(-10, 14): Vector2i(4, 6), Vector2i(-9, 17): Vector2i(3, 6),
	Vector2i(-14, 18): Vector2i(3, 6), Vector2i(-10, 19): Vector2i(4, 6),
}
const BERRY_THICKET_LOG := Vector2i(-13, 19)
const BERRY_THICKET_NOISE_SEED := 24821
const BERRY_THICKET_TINT := Color(1.18, 0.86, 0.92)
const DEEP_FOREST_GROUND_BOUNDS := Rect2i(-16, -1, 12, 13)
const DEEP_FOREST_NOISE_SEED := 8387
const DEEP_FOREST_TREE_SEED := 186

const VETERAN_TREES := [
	Vector2i(-6, -4), Vector2i(-2, -3), Vector2i(3, -3), Vector2i(8, -2),
	Vector2i(13, -4), Vector2i(-2, 1), Vector2i(15, 2), Vector2i(0, 8),
	Vector2i(8, 9), Vector2i(15, 8), Vector2i(-5, 9), Vector2i(-3, 12),
	Vector2i(5, 12), Vector2i(15, 12), Vector2i(44, -10), Vector2i(48, -10),
	Vector2i(52, -10),
]
# Atlas slots for cedar, oak, redwood, willow, spruce, birch and snag.
const LOCAL_TREES := {
	Vector2i(-6, -4): Vector2i(3, 0),
	Vector2i(-2, -3): Vector2i(0, 0),
	Vector2i(3, -3): Vector2i(0, 3),
	Vector2i(8, -2): Vector2i(6, 0),
	Vector2i(13, -4): Vector2i(12, 0),
	Vector2i(15, 2): Vector2i(9, 0),
	# Kevin 2026-11-30: the last code-drawn veteran (by the old home clearing) becomes a generated redwood.
	Vector2i(-2, 1): Vector2i(6, 0),
	Vector2i(0, 8): Vector2i(3, 0),
	Vector2i(8, 9): Vector2i(6, 0),
	Vector2i(15, 8): Vector2i(0, 0),
	Vector2i(-5, 9): Vector2i(12, 0),
	Vector2i(-3, 12): Vector2i(3, 3),
	Vector2i(5, 12): Vector2i(0, 3),
	Vector2i(44, -10): Vector2i(0, 0),
	Vector2i(48, -10): Vector2i(3, 0),
	Vector2i(52, -10): Vector2i(6, 0),
}
const LOCAL_PROPS_ROW := 6
const LOCAL_PROP_COUNT := 12
const GARDEN_PLOT_CELLS: Array[Vector2i] = [Vector2i(7, 2), Vector2i(7, 3), Vector2i(8, 3)]
const GARDEN_SEED_TRAY_ATLAS := Vector2i(4, LOCAL_PROPS_ROW)
const BANK_PROPS := {
	Vector2i(13, 3): 12, Vector2i(10, 3): 13, Vector2i(12, 4): 14,
	Vector2i(10, 8): 14, Vector2i(12, 9): 13, Vector2i(13, 10): 14,
	Vector2i(14, 12): 12, Vector2i(12, 13): 13, Vector2i(12, 14): 14,
}
const POND_BANK_PROPS := {
	Vector2i(21, 2): 3, Vector2i(23, -1): 14, Vector2i(24, -2): 12,
	Vector2i(28, -1): 14, Vector2i(30, 0): 13, Vector2i(30, 2): 14,
	Vector2i(29, 3): 12, Vector2i(28, 4): 3, Vector2i(26, 4): 14,
	Vector2i(24, 4): 13, Vector2i(23, 4): 12, Vector2i(22, 3): 14,
	Vector2i(22, 5): 3, Vector2i(27, 6): 13,
}

const NURSE_LOGS := [
	Vector2i(1, 0), Vector2i(6, 0), Vector2i(-4, 5), Vector2i(-2, 9),
	Vector2i(6, 9), Vector2i(13, 5), Vector2i(14, 11), Vector2i(-5, 12),
]
const ROOT_TANGLES := [
	Vector2i(0, 0), Vector2i(-5, 6), Vector2i(-4, 8), Vector2i(2, 11),
	Vector2i(8, 8), Vector2i(13, 7), Vector2i(16, 1),
]
const LANDMARK_CELLS := [
	Vector2i(7, 5), Vector2i(5, 6), Vector2i(3, 6), Vector2i(9, 6),
	Vector2i(8, 6), Vector2i(6, 7), Vector2i(2, 4),
]
const SHARED_PATH_PROJECT_MARKERS := [
	{"stage": 1, "cell": Vector2i(6, 6), "atlas": Vector2i(13, 6)},
	{"stage": 1, "cell": Vector2i(10, 7), "atlas": Vector2i(12, 6)},
	{"stage": 2, "cell": Vector2i(4, 6), "atlas": Vector2i(13, 6)},
	{"stage": 2, "cell": Vector2i(9, 7), "atlas": Vector2i(12, 6)},
	{"stage": 3, "cell": Vector2i(6, 8), "atlas": Vector2i(3, 6)},
	{"stage": 3, "cell": Vector2i(9, 3), "atlas": Vector2i(3, 6)},
]
const SEASONAL_ACCENTS := {
	"Spring": {"atlas": Vector2i(10, LOCAL_PROPS_ROW), "seed": 173},
	"Summer": {"atlas": Vector2i(3, LOCAL_PROPS_ROW), "seed": 419},
	"Autumn": {"atlas": Vector2i(11, LOCAL_PROPS_ROW), "seed": 761},
	"Winter": {"atlas": Vector2i(2, LOCAL_PROPS_ROW), "seed": 1087},
}
const SEASONAL_ACCENT_COUNT := 7
const SEASONAL_ACCENT_SPACING := 3
const FLOWER_STEWARDSHIP_COUNTS: Array[int] = [0, 2, 5, 8]
const FLOWER_OPENING_BOUNDS := Rect2i(4, 9, 12, 7)
const RESIDENT_SPAWN_CELLS := [Vector2i(4, 3), Vector2i(3, 7), Vector2i(2, 5), Vector2i(18, 13)]
const FOREST_PEBBLE_CELL := Vector2i(6, 3)
const CANOPY_LIGHT := preload("res://art/canopy_light.png")

static var _deep_forest_ground_texture: ImageTexture
static var _berry_thicket_ground_texture: ImageTexture
static var _rocky_ridge_ground_texture: ImageTexture
static var _moonlit_clearing_ground_texture: ImageTexture
static var _shadowless_tile_set: TileSet
var state_tiles: TileMapLayer
var daylight_shadow: Sprite2D
var daylight_shadow_foot := SHADOW_PILOT_FOOT
var daylight_cast_layer: GladeDaylightCastLayer
var shadowless_tile_set: TileSet
var forest_props_atlas: Texture2D
var flower_cast_keys: Array[String] = []
var flower_stewardship_layer: TileMapLayer
var prop_feedback: GladePropFeedback
var tall_grass: GladeTallGrass
var movable_item_sprites: Dictionary = {}
var shared_path_project_layer: TileMapLayer
var resident_trace_layer: ResidentTraceLayer
var shared_path_project_stage := -1
var seasonal_accent_cells: Array[Vector2i] = []
var seasonal_accent_season := ""
var seasonal_accent_atlas := Vector2i(-1, -1)
var deep_forest_tree_seed := DEEP_FOREST_TREE_SEED
var village: GladeVillage

func _ready() -> void:
	z_index = -2
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	shadowless_tile_set = _tile_set_without_baked_contact_ellipses()
	forest_props_atlas = (shadowless_tile_set.get_source(1) as TileSetAtlasSource).texture
	var grass := _add_layer("Grass")
	for y in range(BOUNDS.position.y, BOUNDS.end.y):
		for x in range(BOUNDS.position.x, BOUNDS.end.x):
			var cell := Vector2i(x, y)
			grass.set_cell(cell, 0, _grass_atlas_cell(cell))
	_paint_deep_forest_ground()
	_paint_berry_thicket_ground()
	_paint_rocky_ridge_ground()
	_paint_moonlit_clearing_ground()
	_add_forest_floor_ground()
	var trails := _add_layer("Trails")
	var brook := _add_layer("Brook")
	var all_trails: Array = TRAILS.duplicate()
	all_trails.append(EAST_TRAIL)
	all_trails.append_array(EXTRA_TRAILS)
	all_trails.append_array(VILLAGE.lane_routes())
	_paint_routes(trails, all_trails, 1)
	# The tiles stay as the logical route map; the visible paths are the baked smooth ones.
	if _add_forest_paths():
		trails.visible = false
	# The Brook layer is logical only: the cells mostly covered by river water, so scenery keeps
	# off them. The water itself is drawn by the baked water layer (glade_water.gd).
	_paint_brook_cells(brook)
	brook.visible = false
	var water := WATER_LAYER.new()
	water.name = "Water"
	add_child(water)
	daylight_shadow = Sprite2D.new()
	daylight_shadow.name = "VeteranTreeDaylightShadow"
	daylight_shadow.hide()
	add_child(daylight_shadow)
	daylight_cast_layer = DAYLIGHT_CAST_LAYER.new() as GladeDaylightCastLayer
	daylight_cast_layer.name = "DaylightCasts"
	add_child(daylight_cast_layer)
	var floor_details := _add_layer("ForestFloor")
	var forest := _add_layer("Forest")
	var old_growth := _add_layer("OldGrowth")
	_paint_old_growth(old_growth, trails, brook)
	_paint_deep_forest_props(floor_details, trails, brook, old_growth)
	_paint_mushroom_hollow(floor_details, trails, brook, old_growth)
	_paint_berry_thicket_props(floor_details, trails, brook, old_growth)
	_paint_rocky_ridge_props(floor_details, trails, brook, old_growth)
	_paint_moonlit_clearing_props(floor_details, trails, brook, old_growth)
	_paint_fernlight_grove_props(floor_details, trails, brook, old_growth)
	_paint_forest(forest, trails, brook, old_growth, floor_details)
	_paint_floor(floor_details, trails, brook, forest, old_growth)
	var root_nook := Sprite2D.new()
	root_nook.name = "SharedRootNook"
	root_nook.texture = ROOT_NOOK_TEXTURE
	root_nook.position = Vector2(88, 128)
	root_nook.z_index = 1
	add_child(root_nook)
	var root_size := root_nook.texture.get_size()
	_register_daylight_cast(root_nook.texture, Rect2(Vector2.ZERO, root_size),
		root_nook.position + Vector2(0, root_size.y * 0.5),
		Vector2(-root_size.x * 0.5, -root_size.y + 8.0), "root-nook")
	shared_path_project_layer = _add_layer("SharedPathProject")
	prop_feedback = PROP_FEEDBACK.new()
	prop_feedback.name = "PropFeedback"
	add_child(prop_feedback)
	prop_feedback.initialize(floor_details, old_growth)
	var pond_bank := _add_layer("PondBankPlantsAndStones")
	pond_bank.z_index = 2
	for cell: Vector2i in POND_BANK_PROPS:
		if trails.get_cell_source_id(cell) < 0:
			pond_bank.set_cell(cell, 1, Vector2i(POND_BANK_PROPS[cell], LOCAL_PROPS_ROW))
	_paint_landmarks(_add_layer("Landmarks"))
	village = VILLAGE.new() as GladeVillage
	add_child(village)
	state_tiles = _add_layer("LandmarkState")
	flower_stewardship_layer = _add_layer("FlowerStewardship")
	resident_trace_layer = RESIDENT_TRACE_LAYER.new()
	add_child(resident_trace_layer)
	for item_id: String in MOVABLE_ITEM_TEXTURE_REGIONS:
		var sprite := Sprite2D.new()
		sprite.name = "WorldItem_" + item_id
		var texture := AtlasTexture.new()
		texture.atlas = forest_props_atlas
		texture.region = MOVABLE_ITEM_TEXTURE_REGIONS[item_id]
		texture.filter_clip = true
		sprite.texture = texture
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		sprite.z_index = 2
		add_child(sprite)
		movable_item_sprites[item_id] = sprite
	tall_grass = TALL_GRASS.new()
	tall_grass.name = "TallGrass"
	add_child(tall_grass)
	tall_grass.initialize(self)
	var route_props := ROUTE_PROPS.new()
	route_props.name = "BridgeAndLookout"
	add_child(route_props)
	_give_logs_unique_art()
	_place_rootfall()
	_build_static_daylight_casts()

	var canopy_light := Sprite2D.new()
	canopy_light.name = "CanopyLight"
	canopy_light.texture = CANOPY_LIGHT
	canopy_light.centered = false
	canopy_light.z_index = 1
	canopy_light.position = WORLD_BOUNDS.position
	canopy_light.scale = WORLD_BOUNDS.size / CANOPY_LIGHT.get_size()
	canopy_light.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	add_child(canopy_light)
	set_shared_path_stage(0)

func set_shared_path_stage(stage: int) -> void:
	var normalized_stage := clampi(stage, 0, 3)
	if normalized_stage == shared_path_project_stage:
		return
	shared_path_project_stage = normalized_stage
	for cell in shared_path_project_layer.get_used_cells():
		shared_path_project_layer.erase_cell(cell)
	if normalized_stage == 0:
		return
	var trails := get_node("Trails") as TileMapLayer
	var brook := get_node("Brook") as TileMapLayer
	var floor_details := get_node("ForestFloor") as TileMapLayer
	var forest := get_node("Forest") as TileMapLayer
	var old_growth := get_node("OldGrowth") as TileMapLayer
	for marker: Dictionary in SHARED_PATH_PROJECT_MARKERS:
		if int(marker.stage) > normalized_stage:
			continue
		var cell: Vector2i = marker.cell
		var area := Rect2i(cell, Vector2i.ONE)
		if not _crosses_route(area, trails, brook) and not _crosses_landmarks(area) \
				and not _has_tiles(area, floor_details) and not _has_tiles(area, forest) \
				and not _has_tiles(area, old_growth):
			shared_path_project_layer.set_cell(cell, 1, marker.atlas)

func set_season(season: String) -> void:
	var normalized_season := season if SEASONAL_ACCENTS.has(season) else "Spring"
	if normalized_season == seasonal_accent_season:
		return
	var floor_details := get_node("ForestFloor") as TileMapLayer
	for cell: Vector2i in seasonal_accent_cells:
		if floor_details.get_cell_source_id(cell) == 1 \
				and floor_details.get_cell_atlas_coords(cell) == seasonal_accent_atlas:
			floor_details.erase_cell(cell)
	seasonal_accent_cells.clear()
	seasonal_accent_season = normalized_season
	var accents: Dictionary = SEASONAL_ACCENTS[normalized_season]
	var trails := get_node("Trails") as TileMapLayer
	var brook := get_node("Brook") as TileMapLayer
	var forest := get_node("Forest") as TileMapLayer
	var old_growth := get_node("OldGrowth") as TileMapLayer
	var atlas: Vector2i = accents.atlas
	seasonal_accent_atlas = atlas
	var selected: Dictionary = {}
	var seed := int(accents.seed)
	for _index in SEASONAL_ACCENT_COUNT:
		var best_cell := Vector2i.ZERO
		var best_score := 2147483647
		for y in range(BOUNDS.position.y, BOUNDS.end.y):
			for x in range(BOUNDS.position.x, BOUNDS.end.x):
				var cell := Vector2i(x, y)
				if selected.has(cell) or Rect2i(1, 0, 10, 10).has_point(cell):
					continue
				var spaced := true
				for picked_cell: Vector2i in selected:
					if Vector2(picked_cell).distance_squared_to(Vector2(cell)) < SEASONAL_ACCENT_SPACING * SEASONAL_ACCENT_SPACING:
						spaced = false
						break
				if not spaced:
					continue
				var area := Rect2i(cell, Vector2i.ONE)
				if not _seasonal_scenery_fits(area, trails, brook, floor_details, forest, old_growth):
					continue
				var score := absi(hash(cell + Vector2i(seed, seed * 3)))
				if score < best_score:
					best_score = score
					best_cell = cell
		if best_score == 2147483647:
			break
		selected[best_cell] = true
		seasonal_accent_cells.append(best_cell)
		floor_details.set_cell(best_cell, 1, atlas)
		_register_tile_cast(floor_details, best_cell, Vector2i.ONE)

func _seasonal_scenery_fits(area: Rect2i, trails: TileMapLayer, brook: TileMapLayer,
		floor_details: TileMapLayer, forest: TileMapLayer, old_growth: TileMapLayer) -> bool:
	if POND_CLEARING.intersects(area) or area.has_point(BRIDGE_CELL) or _crosses_landmarks(area):
		return false
	for spawn_cell: Vector2i in RESIDENT_SPAWN_CELLS:
		if area.has_point(spawn_cell):
			return false
	if area.has_point(FOREST_PEBBLE_CELL):
		return false
	if is_instance_valid(tall_grass):
		for patch_cell: Vector2i in tall_grass.patch_cells:
			if area.has_point(patch_cell):
				return false
	return _scenery_fits(area, trails, brook, floor_details) \
		and not _has_tiles(area, forest) and not _has_tiles(area, old_growth)

func _paint_old_growth(layer: TileMapLayer, trails: TileMapLayer, brook: TileMapLayer) -> void:
	for index in VETERAN_TREES.size():
		var cell: Vector2i = VETERAN_TREES[index]
		if cell == FALLEN_VETERAN:
			continue  # this veteran has fallen: its root-fall is the commons (Kevin 2026-11-30)
		var area := Rect2i(cell, Vector2i(3, 3))
		if not _crosses_route(area, trails, brook) and not _crosses_landmarks(area):
			if LOCAL_TREES.has(cell):
				_stamp(layer, cell, LOCAL_TREES[cell], area.size, 1)
				if cell == SHADOW_PILOT_TREE:
					var silhouette := AtlasTexture.new()
					silhouette.atlas = (layer.tile_set.get_source(1) as TileSetAtlasSource).texture
					silhouette.region = Rect2(Vector2(LOCAL_TREES[cell] * TILE_SIZE),
						Vector2(area.size * TILE_SIZE))
					silhouette.filter_clip = true
					daylight_shadow.texture = silhouette
					daylight_shadow.centered = false
					# Ground the cast on the trunk base: the lowest opaque pixel of the stamped tree.
					daylight_shadow_foot = Vector2(SHADOW_PILOT_FOOT.x,
						float(GladeResident.lowest_opaque_row(silhouette) + 1))
					daylight_shadow.offset = -daylight_shadow_foot
			else:
				_stamp(layer, cell, Vector2i(3 * (index % 2), 8), area.size)
	for cell: Vector2i in NURSE_LOGS:
		var area := Rect2i(cell, Vector2i(2, 1))
		if _scenery_fits(area, trails, brook, layer):
			_stamp(layer, cell, Vector2i(10 + 2 * (absi(hash(cell)) % 2), 8), area.size)

	for cell: Vector2i in ROOT_TANGLES:
		var area := Rect2i(cell, Vector2i(2, 1))
		if _scenery_fits(area, trails, brook, layer):
			_stamp(layer, cell, Vector2i(14, 8), area.size)

func _tile_set_without_baked_contact_ellipses() -> TileSet:
	if _shadowless_tile_set != null:
		return _shadowless_tile_set
	var result := TILE_SET.duplicate(true) as TileSet
	var terrain_source := result.get_source(0) as TileSetAtlasSource
	var terrain_image := terrain_source.texture.get_image()
	# Remove only the two authored, separable prop ovals. Their exact palette colors
	# are distinct from the bench timber; never crop the sprite feet.
	_clear_atlas_color(terrain_image, Rect2i(0, 96, 96, 96), Color8(59, 71, 49))
	_clear_atlas_color(terrain_image, Rect2i(96, 96, 96, 64), Color8(61, 68, 45))
	# The two older terrain-atlas trees use small gray pixels for the same footing.
	var winter_tree_area := Rect2i(256, 96, 64, 64)
	for color: Color in [Color8(105, 101, 102), Color8(104, 101, 101),
			Color8(106, 101, 104), Color8(104, 101, 100), Color8(106, 102, 102)]:
		_clear_atlas_color(terrain_image, winter_tree_area, color)
	_clear_atlas_color(terrain_image, Rect2i(384, 96, 64, 64), Color8(95, 107, 98))
	terrain_source.texture = ImageTexture.create_from_image(terrain_image)
	var local_source := result.get_source(1) as TileSetAtlasSource
	var local_image := local_source.texture.get_image()
	# This translucent palette entry is the repeated contact oval under the forest
	# tree atlas sprites; clearing that exact authored color preserves the tree pixels.
	_clear_atlas_color(local_image, Rect2i(Vector2i.ZERO, local_image.get_size()),
		Color8(25, 36, 28, 115))
	local_source.texture = ImageTexture.create_from_image(local_image)
	_shadowless_tile_set = result
	return _shadowless_tile_set

static func _clear_atlas_color(image: Image, area: Rect2i, color: Color) -> void:
	var target := Color8(roundi(color.r * 255.0), roundi(color.g * 255.0),
		roundi(color.b * 255.0), roundi(color.a * 255.0))
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			if image.get_pixel(x, y) == target:
				image.set_pixel(x, y, Color.TRANSPARENT)

func set_daylight_shadow(sun_angle_degrees: float, sunlight: float) -> void:
	var cast_alpha := lerpf(0.20, 0.30, clampf(sunlight, 0.0, 1.0))
	daylight_shadow.visible = daylight_shadow.texture != null
	daylight_shadow.self_modulate = Color(0.10, 0.16, 0.13, cast_alpha)
	# Project the upper silhouette behind the trunk and away from the sun.
	var sweep := sin(deg_to_rad(sun_angle_degrees))
	daylight_shadow.transform = Transform2D(Vector2.RIGHT, Vector2(sweep * 0.92, 0.32),
		Vector2(SHADOW_PILOT_TREE * TILE_SIZE) + daylight_shadow_foot)
	daylight_cast_layer.set_sun(sun_angle_degrees, cast_alpha)

# Every cast pivots on the lowest opaque row of its art (as residents and the veteran tree do), so
# the shadow leaves the object where it touches the ground. The drawn position stays as given.
func _register_daylight_cast(atlas: Texture2D, region: Rect2, origin: Vector2,
		foot_offset: Vector2, cast_key := "") -> void:
	var key := cast_key if not cast_key.is_empty() else "%d:%s:%s:%s" % [
		atlas.get_instance_id(), region.position, region.size, origin]
	var top := origin.y + foot_offset.y
	var foot_row := float(_cast_lowest_row(atlas, region) + 1)
	daylight_cast_layer.register(atlas, region, Vector2(origin.x, top + foot_row),
		Vector2(foot_offset.x, -foot_row), key)

var _cast_foot_rows := {}

func _cast_lowest_row(atlas: Texture2D, region: Rect2) -> int:
	var key := "%d:%s" % [atlas.get_instance_id(), region]
	if not _cast_foot_rows.has(key):
		var cut := AtlasTexture.new()
		cut.atlas = atlas
		cut.region = region
		_cast_foot_rows[key] = GladeResident.lowest_opaque_row(cut)
	return _cast_foot_rows[key]

func _unregister_daylight_cast(cast_key: String) -> void:
	daylight_cast_layer.unregister(cast_key)

func _build_static_daylight_casts() -> void:
	var forest := get_node("Forest") as TileMapLayer
	for cell in forest.get_used_cells():
		var atlas_cell := forest.get_cell_atlas_coords(cell)
		if forest.get_cell_source_id(cell) == 0 and atlas_cell.y == 3 \
				and atlas_cell.x in [6, 8, 10, 12]:
			_register_tile_cast(forest, cell, Vector2i(2, 2))
	var floor_details := get_node("ForestFloor") as TileMapLayer
	for cell in floor_details.get_used_cells():
		var source_id := floor_details.get_cell_source_id(cell)
		var atlas_cell := floor_details.get_cell_atlas_coords(cell)
		if source_id == 1 and atlas_cell.y == LOCAL_PROPS_ROW:
			_register_tile_cast(floor_details, cell, Vector2i.ONE)
	for cell in [MUSHROOM_HOLLOW_LOG, BERRY_THICKET_LOG, MINE_TIMBER_ORIGIN]:
		if floor_details.get_cell_source_id(cell) >= 0:
			_register_tile_cast(floor_details, cell, Vector2i(2, 1))
	var old_growth := get_node("OldGrowth") as TileMapLayer
	for cell in NURSE_LOGS + ROOT_TANGLES:
		if old_growth.get_cell_source_id(cell) >= 0:
			_register_tile_cast(old_growth, cell, Vector2i(2, 1))
	for cell in BERRY_THICKET_BUSHES:
		if floor_details.get_cell_source_id(cell) == 0:
			_register_tile_cast(floor_details, cell, Vector2i.ONE)
	var pond_bank := get_node("PondBankPlantsAndStones") as TileMapLayer
	for cell in pond_bank.get_used_cells():
		if pond_bank.get_cell_source_id(cell) == 1 \
				and pond_bank.get_cell_atlas_coords(cell).y == LOCAL_PROPS_ROW:
			_register_tile_cast(pond_bank, cell, Vector2i.ONE)
	var landmarks := get_node("Landmarks") as TileMapLayer
	for cell in LANDMARK_CELLS:
		_register_tile_cast(landmarks, cell, Vector2i.ONE)
	for prop: Dictionary in prop_feedback.props:
		if prop.kind not in [&"tree", &"mushroom"]:
			continue
		var sprite := prop.sprite as Sprite2D
		var pivot := prop.pivot as Node2D
		var atlas_texture := sprite.texture as AtlasTexture
		var size := atlas_texture.region.size
		var foot_offset := Vector2(-size.x * 0.5, -size.y + (12.0 if prop.kind == &"tree" else 5.0))
		_register_daylight_cast(atlas_texture.atlas, atlas_texture.region, pivot.position, foot_offset,
			"%s:%s" % [str(prop.kind), str(prop.key)])

func _register_tile_cast(layer: TileMapLayer, cell: Vector2i, size: Vector2i) -> void:
	var source_id := layer.get_cell_source_id(cell)
	if source_id < 0:
		return
	var source := layer.tile_set.get_source(source_id) as TileSetAtlasSource
	if source == null:
		return
	var region := Rect2(Vector2(layer.get_cell_atlas_coords(cell) * TILE_SIZE),
		Vector2(size * TILE_SIZE))
	var foot := Vector2(cell * TILE_SIZE) + Vector2(size.x * 16.0, size.y * TILE_SIZE - 4.0)
	_register_daylight_cast(source.texture, region, foot,
		Vector2(-region.size.x * 0.5, -region.size.y + 8.0))

func _scenery_fits(area: Rect2i, trails: TileMapLayer, brook: TileMapLayer, layer: TileMapLayer) -> bool:
	return not _crosses_route(area, trails, brook) and not _crosses_landmarks(area) and not _has_tiles(area, layer)

func _paint_deep_forest_props(layer: TileMapLayer, trails: TileMapLayer, brook: TileMapLayer,
		old_growth: TileMapLayer) -> void:
	for pocket: Dictionary in DEEP_FOREST_POCKETS:
		for cell: Vector2i in pocket.props:
			if _scenery_fits(Rect2i(cell, Vector2i.ONE), trails, brook, old_growth):
				var tile: Vector2i = pocket.props[cell]
				var source := 1 if tile.y == LOCAL_PROPS_ROW else 0
				layer.set_cell(cell, source, tile)

func _paint_mushroom_hollow(layer: TileMapLayer, trails: TileMapLayer, brook: TileMapLayer,
		old_growth: TileMapLayer) -> void:
	for cell: Vector2i in MUSHROOM_HOLLOW_PROPS:
		if _scenery_fits(Rect2i(cell, Vector2i.ONE), trails, brook, old_growth):
			layer.set_cell(cell, 1, MUSHROOM_HOLLOW_PROPS[cell])
	var log_area := Rect2i(MUSHROOM_HOLLOW_LOG, Vector2i(2, 1))
	if _scenery_fits(log_area, trails, brook, old_growth):
		_stamp(layer, MUSHROOM_HOLLOW_LOG, Vector2i(10, 8), log_area.size)

func _paint_berry_thicket_props(layer: TileMapLayer, trails: TileMapLayer, brook: TileMapLayer,
		old_growth: TileMapLayer) -> void:
	for cell: Vector2i in BERRY_THICKET_BUSHES:
		var area := Rect2i(cell, Vector2i.ONE)
		if BERRY_THICKET_BOUNDS.has_point(cell) and _scenery_fits(area, trails, brook, old_growth):
			layer.set_cell(cell, 0, BERRY_THICKET_BUSHES[cell])
	var log_area := Rect2i(BERRY_THICKET_LOG, Vector2i(2, 1))
	if BERRY_THICKET_BOUNDS.encloses(log_area) and _scenery_fits(log_area, trails, brook, old_growth):
		_stamp(layer, BERRY_THICKET_LOG, Vector2i(10, 8), log_area.size)

func _paint_rocky_ridge_props(layer: TileMapLayer, trails: TileMapLayer, brook: TileMapLayer,
		old_growth: TileMapLayer) -> void:
	for cell: Vector2i in ROCKY_RIDGE_STONES:
		if ROCKY_RIDGE_BOUNDS.has_point(cell) and _scenery_fits(Rect2i(cell, Vector2i.ONE), trails, brook, old_growth):
			layer.set_cell(cell, 1, Vector2i(ROCKY_RIDGE_STONES[cell], LOCAL_PROPS_ROW))
	for cell: Vector2i in MINE_STONES:
		if ROCKY_RIDGE_BOUNDS.has_point(cell) and _scenery_fits(Rect2i(cell, Vector2i.ONE), trails, brook, old_growth):
			layer.set_cell(cell, 1, Vector2i(MINE_STONES[cell], LOCAL_PROPS_ROW))
	var timber_area := Rect2i(MINE_TIMBER_ORIGIN, Vector2i(2, 1))
	if ROCKY_RIDGE_BOUNDS.encloses(timber_area) and _scenery_fits(timber_area, trails, brook, old_growth):
		_stamp(layer, MINE_TIMBER_ORIGIN, Vector2i(10, 8), timber_area.size)

func _paint_moonlit_clearing_props(layer: TileMapLayer, trails: TileMapLayer, brook: TileMapLayer,
		old_growth: TileMapLayer) -> void:
	for cell: Vector2i in MOONLIT_CLEARING_STONES:
		if MOONLIT_CLEARING_BOUNDS.has_point(cell) \
				and _scenery_fits(Rect2i(cell, Vector2i.ONE), trails, brook, old_growth):
			layer.set_cell(cell, 1, Vector2i(MOONLIT_CLEARING_STONES[cell], LOCAL_PROPS_ROW))

func _paint_fernlight_grove_props(layer: TileMapLayer, trails: TileMapLayer, brook: TileMapLayer,
		old_growth: TileMapLayer) -> void:
	for cell: Vector2i in FERNLIGHT_GROVE_PROPS:
		if FERNLIGHT_GROVE_BOUNDS.has_point(cell) \
				and _scenery_fits(Rect2i(cell, Vector2i.ONE), trails, brook, old_growth):
			layer.set_cell(cell, 1, FERNLIGHT_GROVE_PROPS[cell])

func _paint_floor(
	layer: TileMapLayer, trails: TileMapLayer, brook: TileMapLayer, forest: TileMapLayer, old_growth: TileMapLayer
) -> void:
	var pocket_noise := _deep_forest_noise()
	for y in range(BOUNDS.position.y, BOUNDS.end.y):
		for x in range(BOUNDS.position.x, BOUNDS.end.x):
			var cell := Vector2i(x, y)
			var area := Rect2i(cell, Vector2i.ONE)
			if POND_CLEARING.has_point(cell):
				continue
			if _crosses_route(area, trails, brook) or _crosses_landmarks(area) 					or VILLAGE.blocks_scenery(area):
				continue
			if forest.get_cell_source_id(cell) >= 0 or old_growth.get_cell_source_id(cell) >= 0 \
					or layer.get_cell_source_id(cell) >= 0:
				continue
			if BANK_PROPS.has(cell):
				layer.set_cell(cell, 1, Vector2i(BANK_PROPS[cell], LOCAL_PROPS_ROW))
				continue
			var variation := absi(hash(cell))
			var open_glade := Rect2i(2, 1, 8, 7).has_point(cell)
			var spacing := 5 if open_glade else 3
			if variation % spacing != 0:
				continue
			var pocket_column := _deep_forest_floor_column(cell, pocket_noise)
			if pocket_column >= 0:
				layer.set_cell(cell, 0, Vector2i(pocket_column, 8 + (variation >> 7) % 2))
			elif (variation >> 7) % 3 == 0:
				layer.set_cell(cell, 0, Vector2i(6 + (variation >> 5) % 4, 8 + (variation >> 7) % 2))
			else:
				layer.set_cell(cell, 1, Vector2i((variation >> 4) % LOCAL_PROP_COUNT, LOCAL_PROPS_ROW))

# Cells where walking crosses water: fords and bridges over the rivers, the west bridge and its
# approach, and walkable village props (ferry dock, village bridge).
static func water_crossing_cells() -> Dictionary:
	var cells := WATER.crossing_cells()
	for x in range(10, 13):
		cells[Vector2i(x, BRIDGE_CELL.y)] = true
	for placement: Dictionary in VILLAGE.data().get("placements", []):
		if bool(VILLAGE.data().sprites[placement.sprite].walkable):
			for cell: Vector2i in VILLAGE.footprint_cells(placement):
				cells[cell] = true
	return cells

func _paint_brook_cells(brook: TileMapLayer) -> void:
	var walkable := water_crossing_cells()
	for cell: Vector2i in WATER.brook_cells():
		if not walkable.has(cell):
			brook.set_cell(cell, 0, Vector2i(15, 2))

func _village_brook_route() -> Array[Vector2i]:
	var route: Array[Vector2i] = []
	for raw: Array in VILLAGE.data().get("water", []):
		route.append(VILLAGE.cell_of(raw))
	return route

# Every authored route: glade trails, regional trails and the village lanes.
static func all_routes() -> Array:
	var routes: Array = TRAILS.duplicate()
	routes.append(EAST_TRAIL)
	routes.append_array(EXTRA_TRAILS)
	routes.append_array(VILLAGE.lane_routes())
	return routes

func _crosses_landmarks(area: Rect2i) -> bool:
	if area.intersects(Rect2i(6, 2, 3, 2)):
		return true
	for cell: Vector2i in LANDMARK_CELLS:
		if area.has_point(cell):
			return true
	return false

func resident_navigation_obstacles() -> Array[Rect2]:
	# Solid families follow their authored map footprints: garden beds, evergreen and old-growth trees, woody debris,
	# thicket bushes, and named rock clusters. The meeting stump, mailbox,
	# berry/clover targets, mushrooms, small floor flora, and visual overlays stay
	# passable; Trails and the bridge retain their separate route/water rules.
	var obstacles: Array[Rect2] = [GARDEN_NAVIGATION_BLOCKER]
	_append_evergreen_obstacles(obstacles)
	_append_old_growth_obstacles(obstacles)
	_append_floor_prop_obstacles(obstacles)
	_append_pond_bank_obstacles(obstacles)
	obstacles.append_array(VILLAGE.navigation_obstacles())
	return obstacles

func _append_evergreen_obstacles(obstacles: Array[Rect2]) -> void:
	var forest := get_node("Forest") as TileMapLayer
	for cell: Vector2i in forest.get_used_cells():
		var atlas := forest.get_cell_atlas_coords(cell)
		if forest.get_cell_source_id(cell) == 0 and atlas.y == 3 \
				and atlas.x in [6, 8, 10, 12]:
			obstacles.append(_tile_footprint(cell, Vector2i(2, 2)))

func _append_old_growth_obstacles(obstacles: Array[Rect2]) -> void:
	# Tree stamps are extracted into sprites; keep their original 3 × 3 map
	# footprints even when foreground sorting offsets the visual pivot.
	for prop: Dictionary in prop_feedback.props:
		if prop.kind != &"tree":
			continue
		var footprint: Rect2 = prop.get("navigation_footprint", Rect2())
		if footprint.has_area():
			obstacles.append(footprint)
	# Remaining OldGrowth atlas cells are the authored nurse logs and root tangles.
	var old_growth := get_node("OldGrowth") as TileMapLayer
	for cell: Vector2i in old_growth.get_used_cells():
		obstacles.append(_tile_footprint(cell))

# Logs pile reskin (#221) and Kevin 2026-11-30: never the same sprite twice. Every 2-cell log stamp
# (the hollow-log atlas tiles in ForestFloor and OldGrowth) is replaced by its own generated sprite
# from art/props/logs/ (the mine timber by one from art/props/log_piles/), placed at the same cells
# with the same footprint, collision and cast. A placement beyond the available art keeps its tile.
const LOG_ART_DIRS := {"logs": "res://art/props/logs/", "log_piles": "res://art/props/log_piles/"}
const LOG_ATLAS_LEFT: Array[Vector2i] = [Vector2i(10, 8), Vector2i(12, 8)]
var log_props: Array[Dictionary] = []  # {cell, layer, texture, sprite, pool, key, clearance}

func _give_logs_unique_art() -> void:
	var placements: Array = []  # [cell, layer, pool]
	for layer_name: String in ["ForestFloor", "OldGrowth"]:
		var layer := get_node(layer_name) as TileMapLayer
		var cells: Array[Vector2i] = layer.get_used_cells()
		cells.sort()
		for cell: Vector2i in cells:
			if layer.get_cell_source_id(cell) == 0 and LOG_ATLAS_LEFT.has(layer.get_cell_atlas_coords(cell)):
				var kind := "log_piles" if cell == MINE_TIMBER_ORIGIN else "logs"
				placements.append([cell, layer, LOG_ART_DIRS[kind]])
	var keys: Array = []
	for placement: Array in placements:
		keys.append([log_key(placement[0]), placement[2]])
	var assigned := UniqueArt.assign(keys)
	for placement: Array in placements:
		var cell: Vector2i = placement[0]
		var layer: TileMapLayer = placement[1]
		var key := log_key(cell)
		if not assigned.has(key):
			continue
		var texture := GladeVillage.load_texture_file(UniqueArt.path_of(placement[2], assigned[key]))
		if texture == null:
			continue
		layer.erase_cell(cell)
		layer.erase_cell(cell + Vector2i.RIGHT)
		var sprite := Sprite2D.new()
		sprite.name = "Log_%d_%d" % [cell.x, cell.y]
		sprite.centered = false
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		add_child(sprite)
		move_child(sprite, layer.get_index() + 1)
		var log_prop := {"cell": cell, "layer": str(layer.name), "texture": texture, "sprite": sprite,
			"pool": placement[2], "key": key,
			"clearance": SCENERY_NAVIGATION_CLEARANCE if layer.name == "ForestFloor" else 0.0}
		log_props.append(log_prop)
		_set_log_texture(log_prop, texture)

# The root-fall commons (Kevin 2026-11-30: at the old clearing by the meeting stump). A big generated
# redwood root-fall from art/props/rootfall/ (right-click to switch candidates, UniqueArt). It stands
# on ROOTFALL_RECT (tiles), bottom-aligned; scenery under it is cleared and its lower half is solid.
const ROOTFALL_RECT := Rect2i(-3, -3, 6, 4)
# Kevin 2026-11-30: the root-fall is the veteran tree that stood at this cell, fallen.
const FALLEN_VETERAN := Vector2i(-2, -3)
const ROOTFALL_POOL := "res://art/props/rootfall/"
const ROOTFALL_KEY := "rootfall:commons"
var rootfall_sprite: Sprite2D
# Floor flora is cleared from the terrace and the ground its props stand on.
const COMMONS_CLEAR_RECT := Rect2i(3, 0, 7, 4)
var commons_props: RootfallCommons

func _place_rootfall() -> void:
	_clear_scenery(ROOTFALL_RECT)
	_clear_scenery(PASTURE_RECT)  # the open short-grass pasture beside it
	rootfall_sprite = Sprite2D.new()
	rootfall_sprite.name = "RootfallCommons"
	rootfall_sprite.centered = false
	rootfall_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	rootfall_sprite.z_index = 1
	add_child(rootfall_sprite)
	refresh_rootfall()
	# The commons in front of it (Kevin 2026-11-30): terrace, benches, rain shelter, jar-lanterns.
	_clear_scenery(COMMONS_CLEAR_RECT)
	commons_props = RootfallCommons.new()
	add_child(commons_props)
	commons_props.setup(self)

func _clear_scenery(rect: Rect2i) -> void:
	# Old-growth trees and mushrooms were already lifted out of their tile layers into prop sprites.
	var area := Rect2(Vector2(rect.position * TILE_SIZE), Vector2(rect.size * TILE_SIZE))
	var kept: Array[Dictionary] = []
	for prop: Dictionary in prop_feedback.props:
		var footprint: Rect2 = prop.get("navigation_footprint", Rect2())
		var pivot := prop.pivot as Node2D
		var hit := footprint.intersects(area) if footprint.has_area() else area.has_point(pivot.position)
		if hit:
			# Drop it from the firefly shadow group first: that list is read every frame.
			for node in pivot.find_children("*", "LightOccluder2D", true, false):
				for group in node.get_groups():
					node.remove_from_group(group)
			pivot.free()
		else:
			kept.append(prop)
	prop_feedback.props = kept
	for layer_name: String in ["ForestFloor", "Forest", "OldGrowth"]:
		var layer := get_node(layer_name) as TileMapLayer
		for cell: Vector2i in layer.get_used_cells():
			# Forest and old-growth stamps cover up to 3 x 3 cells right and down from their anchor.
			if Rect2i(cell, Vector2i(3, 3)).intersects(rect):
				layer.erase_cell(cell)

func refresh_rootfall() -> void:
	var assigned := UniqueArt.assign([[ROOTFALL_KEY, ROOTFALL_POOL]])
	var texture: Texture2D = null
	if assigned.has(ROOTFALL_KEY):
		texture = GladeVillage.load_texture_file(UniqueArt.path_of(ROOTFALL_POOL, assigned[ROOTFALL_KEY]))
	rootfall_sprite.texture = texture
	rootfall_sprite.visible = texture != null
	if texture == null:
		return
	var area := Rect2(Vector2(ROOTFALL_RECT.position * TILE_SIZE), Vector2(ROOTFALL_RECT.size * TILE_SIZE))
	var size := texture.get_size()
	rootfall_sprite.position = Vector2(area.get_center().x - size.x * 0.5, area.end.y - size.y)
	_register_daylight_cast(texture, Rect2(Vector2.ZERO, size), rootfall_sprite.position + Vector2(size.x * 0.5, size.y),
		Vector2(-size.x * 0.5, -size.y), "rootfall")

func rootfall_target_at(world_point: Vector2) -> Dictionary:
	if rootfall_sprite != null and rootfall_sprite.visible 			and rootfall_sprite.is_pixel_opaque(rootfall_sprite.to_local(world_point)):
		return {"key": ROOTFALL_KEY, "pool": ROOTFALL_POOL, "label": "Root-fall commons", "asset_id": ROOTFALL_KEY,
			"on_change": refresh_rootfall}
	return {}

func _append_rootfall_obstacles(obstacles: Array[Rect2]) -> void:
	if rootfall_sprite == null or not rootfall_sprite.visible:
		return
	var solid := Rect2i(ROOTFALL_RECT.position + Vector2i(0, ROOTFALL_RECT.size.y / 2),
		Vector2i(ROOTFALL_RECT.size.x, ROOTFALL_RECT.size.y / 2))
	obstacles.append(Rect2(Vector2(solid.position * TILE_SIZE), Vector2(solid.size * TILE_SIZE)).grow(-4.0))

static func log_key(cell: Vector2i) -> String:
	return "log:%d,%d" % [cell.x, cell.y]

func _set_log_texture(log_prop: Dictionary, texture: Texture2D) -> void:
	var sprite: Sprite2D = log_prop.sprite
	var cell: Vector2i = log_prop.cell
	log_prop.texture = texture
	sprite.texture = texture
	sprite.position = Vector2(cell * TILE_SIZE) + Vector2(0, TILE_SIZE - texture.get_height())
	var size := texture.get_size()
	_register_daylight_cast(texture, Rect2(Vector2.ZERO, size),
		sprite.position + Vector2(size.x * 0.5, size.y), Vector2(-size.x * 0.5, -size.y), "log:%s" % cell)

# Re-applies the remembered log picks after a choice in the right-click menu.
func refresh_logs() -> void:
	var keys: Array = []
	for log_prop: Dictionary in log_props:
		keys.append([log_prop.key, log_prop.pool])
	var assigned := UniqueArt.assign(keys)
	for log_prop: Dictionary in log_props:
		if not assigned.has(log_prop.key):
			(log_prop.sprite as Sprite2D).visible = false
			continue
		var texture := GladeVillage.load_texture_file(UniqueArt.path_of(log_prop.pool, assigned[log_prop.key]))
		if texture != null:
			(log_prop.sprite as Sprite2D).visible = true
			_set_log_texture(log_prop, texture)

# The log sprite under a world point, as a chooser target, or {}.
func log_target_at(world_point: Vector2) -> Dictionary:
	for log_prop: Dictionary in log_props:
		var sprite: Sprite2D = log_prop.sprite
		if sprite.visible and sprite.is_pixel_opaque(sprite.to_local(world_point)):
			return {"key": log_prop.key, "pool": log_prop.pool, "label": "Log", "asset_id": log_prop.key,
				"on_change": refresh_logs}
	return {}

func _append_log_obstacles(obstacles: Array[Rect2]) -> void:
	for log_prop: Dictionary in log_props:
		for dx in 2:
			obstacles.append(_tile_footprint(log_prop.cell + Vector2i(dx, 0), Vector2i.ONE, log_prop.clearance))

func _append_floor_prop_obstacles(obstacles: Array[Rect2]) -> void:
	_append_log_obstacles(obstacles)
	_append_rootfall_obstacles(obstacles)
	var floor_details := get_node("ForestFloor") as TileMapLayer
	for cell: Vector2i in floor_details.get_used_cells():
		var source_id := floor_details.get_cell_source_id(cell)
		var atlas := floor_details.get_cell_atlas_coords(cell)
		var solid_stone := source_id == 1 and atlas.y == 6 and atlas.x in [12, 13, 14]
		var solid_log := source_id == 0 and atlas.y == 8 and atlas.x in [10, 11]
		var solid_thicket := BERRY_THICKET_BUSHES.has(cell) and source_id == 0
		if solid_stone or solid_log or solid_thicket:
			obstacles.append(_tile_footprint(cell, Vector2i.ONE, SCENERY_NAVIGATION_CLEARANCE))

func _append_pond_bank_obstacles(obstacles: Array[Rect2]) -> void:
	var pond_bank := get_node("PondBankPlantsAndStones") as TileMapLayer
	for cell: Vector2i in pond_bank.get_used_cells():
		var atlas := pond_bank.get_cell_atlas_coords(cell)
		if pond_bank.get_cell_source_id(cell) == 1 and atlas.y == 6 \
				and atlas.x in [12, 13, 14]:
			obstacles.append(_tile_footprint(cell, Vector2i.ONE, SCENERY_NAVIGATION_CLEARANCE))

func _tile_footprint(cell: Vector2i, size := Vector2i.ONE, clearance := 0.0) -> Rect2:
	return Rect2(Vector2(cell * TILE_SIZE), Vector2(size * TILE_SIZE)).grow(clearance)

func _paint_forest(
	layer: TileMapLayer, trails: TileMapLayer, brook: TileMapLayer, old_growth: TileMapLayer,
	pocket_props: TileMapLayer
) -> void:
	for y in range(BOUNDS.position.y, BOUNDS.end.y - 1, 2):
		var row_offset := absi(hash(y)) % 2
		for x in range(BOUNDS.position.x + row_offset, BOUNDS.end.x - 1, 2):
			var cell := Vector2i(x, y)
			var base_footprint := Rect2i(cell, Vector2i(2, 2))
			var deep_forest_candidate := base_footprint.intersects(DEEP_FOREST_BOUNDS)
			if deep_forest_candidate:
				cell += _deep_forest_tree_jitter(cell, deep_forest_tree_seed)
			var variation := absi(hash(cell))
			var footprint := Rect2i(cell, Vector2i(2, 2))
			if deep_forest_candidate and not DEEP_FOREST_GROUND_BOUNDS.encloses(footprint):
				continue
			if footprint.intersects(POND_CLEARING):
				continue
			if footprint.intersects(MOONLIT_CLEARING_OPEN_AREA) or VILLAGE.blocks_scenery(footprint):
				continue
			var nearest_to_glade := Vector2(209, 157).clamp(
				Vector2(footprint.position * TILE_SIZE), Vector2(footprint.end * TILE_SIZE))
			var clearing_offset := (nearest_to_glade - Vector2(209, 157)) / Vector2(176, 125)
			if clearing_offset.length_squared() < 0.90 or variation % 7 == 0:
				continue
			if _crosses_route(footprint, trails, brook) or _has_tiles(footprint, old_growth) \
					or _has_tiles(footprint, pocket_props) or _has_tiles(footprint, layer):
				continue
			_stamp(layer, cell, Vector2i(6 + 2 * (variation % 4), 3), footprint.size)

static func _deep_forest_tree_jitter(cell: Vector2i, seed_value: int) -> Vector2i:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(cell + Vector2i(seed_value, seed_value * 3))
	return Vector2i(rng.randi_range(-1, 1), rng.randi_range(-1, 1))

func _crosses_route(area: Rect2i, trails: TileMapLayer, brook: TileMapLayer) -> bool:
	return _has_tiles(area, trails) or _has_tiles(area, brook)

func _has_tiles(area: Rect2i, layer: TileMapLayer) -> bool:
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			if layer.get_cell_source_id(Vector2i(x, y)) >= 0:
				return true
	return false

func _paint_landmarks(layer: TileMapLayer) -> void:
	_stamp(layer, Vector2i(6, 2), Vector2i(3, 3), Vector2i(3, 2))
	for index in LANDMARK_CELLS.size():
		layer.set_cell(LANDMARK_CELLS[index], 0, Vector2i(index, 6))

func _landmark_sprite(atlas: Texture2D, tiles: Rect2i) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.texture = atlas
	sprite.region_enabled = true
	sprite.region_filter_clip_enabled = true
	sprite.region_rect = Rect2(Vector2(tiles.position * TILE_SIZE), Vector2(tiles.size * TILE_SIZE))
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sprite.centered = false
	return sprite

func update_resident_traces(
	traces: Array[Dictionary], current_minute: int, residents: Array,
	map_grid: AStarGrid2D
) -> void:
	resident_trace_layer.refresh_traces(traces, current_minute, residents, map_grid)

func update_landmarks(ripe: bool, berries: int, clover: int, unread: bool) -> void:
	# Atlas columns 3–6 show one or two berries per bush tile, west then east.
	_set_state_tile(Vector2i(8, 6), 2 + mini(berries, 2), berries > 0)
	_set_state_tile(Vector2i(9, 6), 2 + mini(berries, 4), berries > 2)
	_set_state_tile(Vector2i(3, 6), 6 + mini(clover, 4), clover > 0)
	_set_state_tile(Vector2i(5, 6), 11, unread)

func region_name_at(world_position: Vector2) -> String:
	var cell := Vector2i(floori(world_position.x / TILE_SIZE), floori(world_position.y / TILE_SIZE))
	for region: Dictionary in REGIONS:
		if bool(region.get("rect", false)):
			if region.bounds.has_point(cell):
				return str(region.name)
		elif _inside_region_shape(region.bounds, cell):
			return str(region.name)
	return "Wild Deep"

func update_movable_items(items: Dictionary) -> void:
	for item_id: String in movable_item_sprites:
		var state: Variant = items.get(item_id)
		var sprite: Sprite2D = movable_item_sprites[item_id]
		sprite.visible = state is GladeMovableItem
		if state is GladeMovableItem:
			sprite.position = state.position
			var region: Rect2 = MOVABLE_ITEM_TEXTURE_REGIONS[item_id]
			_register_daylight_cast(forest_props_atlas, region, state.position + Vector2(0, 14),
				Vector2(-16, -28), "item:" + item_id)
			_clear_seasonal_accent_at(state.position)
		else:
			_unregister_daylight_cast("item:" + item_id)

func _clear_seasonal_accent_at(world_position: Vector2) -> void:
	var cell := Vector2i(floori(world_position.x / TILE_SIZE), floori(world_position.y / TILE_SIZE))
	if not seasonal_accent_cells.has(cell):
		return
	var floor_details := get_node("ForestFloor") as TileMapLayer
	if floor_details.get_cell_source_id(cell) == 1 \
			and floor_details.get_cell_atlas_coords(cell) == seasonal_accent_atlas:
		floor_details.erase_cell(cell)
	seasonal_accent_cells.erase(cell)

# Forest floor everywhere (Kevin 2026-11-30): one baked texture over the grass and region grounds,
# under the trails (tools/forest_floor/bake_floor.gd). It is transparent where grass stays (the
# pasture, Dewmeadow, the Flower Opening) and over Rocky Ridge's stony ground.
const FOREST_FLOOR_TEXTURE := "res://art/ground/forest_floor.png"
var forest_floor_ground: Sprite2D

func _add_forest_floor_ground() -> void:
	var texture := GladeVillage.load_texture_file(FOREST_FLOOR_TEXTURE)
	if texture == null:
		return
	forest_floor_ground = Sprite2D.new()
	forest_floor_ground.name = "ForestFloorGround"
	forest_floor_ground.texture = texture
	forest_floor_ground.centered = false
	forest_floor_ground.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	forest_floor_ground.position = WORLD_BOUNDS.position
	add_child(forest_floor_ground)

# Smooth code-drawn paths (Kevin 2026-11-30), baked by tools/forest_floor/bake_paths.gd from
# path_routes(): main routes wide packed earth, minor spurs thin and blended into the forest.
const FOREST_PATHS_TEXTURE := "res://art/ground/forest_paths.png"
var forest_paths: Sprite2D

func _add_forest_paths() -> bool:
	var texture := GladeVillage.load_texture_file(FOREST_PATHS_TEXTURE)
	if texture == null:
		return false
	forest_paths = Sprite2D.new()
	forest_paths.name = "ForestPaths"
	forest_paths.texture = texture
	forest_paths.centered = false
	forest_paths.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	forest_paths.position = WORLD_BOUNDS.position
	add_child(forest_paths)
	return true

# The homestead gardens: placeholder tilled-soil rectangles under the shared crop tiles.
# Intended reskin: proper self-contained garden-plot art per homestead (see TODO.md).
var homestead_soil: Node2D
# Winter kale has its own three-stage art (art/crops/winter_kale/stage_<n>.png: 16, 24 and 32 px),
# drawn on the bed cell, rooted near the bottom of the soil strip. Ripe kale alternates between two
# looks by bed (Kevin 2026-11-30: stage_3 and stage_3b).
const KALE_ART_DIR := "res://art/crops/winter_kale/"
var kale_sprites := {}  # Vector2i cell -> Sprite2D

func _show_kale(cell: Vector2i, stage: int, bed_index := 0) -> bool:
	var variant := "b" if stage == 3 and bed_index % 2 == 1 else ""
	var texture := GladeVillage.load_texture_file(KALE_ART_DIR + "stage_%d%s.png" % [stage, variant])
	if texture == null:
		return false
	var sprite: Sprite2D = kale_sprites.get(cell)
	if sprite == null:
		sprite = Sprite2D.new()
		sprite.name = "Kale_%d_%d" % [cell.x, cell.y]
		sprite.centered = false
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		add_child(sprite)
		move_child(sprite, state_tiles.get_index() + 1)
		kale_sprites[cell] = sprite
	sprite.texture = texture
	var size := texture.get_size()
	sprite.position = Vector2(cell * TILE_SIZE) + Vector2((TILE_SIZE - size.x) * 0.5, TILE_SIZE - 3.0 - size.y).round()
	sprite.visible = true
	return true

func _hide_kale(cell: Vector2i) -> void:
	var sprite: Sprite2D = kale_sprites.get(cell)
	if sprite != null:
		sprite.visible = false

func update_homestead_gardens(homestead) -> void:
	if homestead_soil == null:
		homestead_soil = Node2D.new()
		homestead_soil.name = "HomesteadSoil"
		homestead_soil.z_index = -1
		add_child(homestead_soil)
		for key: String in homestead.keys():
			for cell: Vector2i in homestead.bed_cells(key):
				var soil := ColorRect.new()
				soil.color = Color("#4b3a2a")
				soil.position = Vector2(cell * TILE_SIZE) + Vector2(2, 8)
				soil.size = Vector2(TILE_SIZE - 4, TILE_SIZE - 12)
				soil.mouse_filter = Control.MOUSE_FILTER_IGNORE
				homestead_soil.add_child(soil)
	for key: String in homestead.keys():
		var lifecycle: GardenLifecycle = homestead.lifecycle(key)
		var cells: Array[Vector2i] = homestead.bed_cells(key)
		for bed_index in cells.size():
			var bed: Dictionary = lifecycle.beds.get(lifecycle.bed_ids[bed_index], {})
			var stage := clampi(int(bed.get("growth_stage", 0)), 0, 3)
			var cell: Vector2i = cells[bed_index]
			var slot := bed_index % 3
			var is_kale := str(bed.get("crop_id", "carrot")) == GardenLifecycle.WINTER_CROP
			if stage > 0 and is_kale and _show_kale(cell, stage, bed_index):
				state_tiles.erase_cell(cell)
				continue
			_hide_kale(cell)
			if stage == 0:
				if str(bed.get("state", "")) == "seed_sorted":
					state_tiles.set_cell(cell, 1, GARDEN_SEED_TRAY_ATLAS)
				else:
					state_tiles.erase_cell(cell)
			# Winter kale falls back to the turnip cues only if its own art is missing.
			elif str(bed.get("crop_id", "carrot")) in ["turnip", GardenLifecycle.WINTER_CROP]:
				state_tiles.set_cell(cell, 0, Vector2i(slot + (stage - 1) * 3, 11))
			elif stage == 3:
				_set_state_tile(cell, slot, true)
			else:
				state_tiles.set_cell(cell, 0, Vector2i(6 + slot + (stage - 1) * 3, 10))

func update_flower_stewardship(stage: int, residents: Array) -> void:
	flower_stewardship_layer.clear()
	var next_flower_cast_keys: Array[String] = []
	var normalized_stage := clampi(stage, 0, FLOWER_STEWARDSHIP_COUNTS.size() - 1)
	var target_count := FLOWER_STEWARDSHIP_COUNTS[normalized_stage]
	if target_count == 0:
		for cast_key in flower_cast_keys:
			_unregister_daylight_cast(cast_key)
		flower_cast_keys.clear()
		return
	var trails := get_node("Trails") as TileMapLayer
	var brook := get_node("Brook") as TileMapLayer
	var landmarks := get_node("Landmarks") as TileMapLayer
	var floor_details := get_node("ForestFloor") as TileMapLayer
	var forest := get_node("Forest") as TileMapLayer
	var old_growth := get_node("OldGrowth") as TileMapLayer
	var candidates: Array[Vector2i] = []
	for y in range(FLOWER_OPENING_BOUNDS.position.y, FLOWER_OPENING_BOUNDS.end.y):
		for x in range(FLOWER_OPENING_BOUNDS.position.x, FLOWER_OPENING_BOUNDS.end.x):
			var candidate := Vector2i(x, y)
			var center := (Vector2(candidate) + Vector2(0.5, 0.5)) * TILE_SIZE
			if center.distance_to(Vector2(336, 496)) < 24.0:
				continue
			if _flower_stewardship_cell_is_clear(candidate, trails, brook, landmarks,
					floor_details, forest, old_growth, state_tiles):
				candidates.append(candidate)
	candidates.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		var rank_a := absi(hash(a))
		var rank_b := absi(hash(b))
		return rank_a < rank_b or (rank_a == rank_b and (a.y < b.y or (a.y == b.y and a.x < b.x))))
	for index in mini(target_count, candidates.size()):
		var cell: Vector2i = candidates[index]
		if shared_path_project_layer.get_cell_source_id(cell) >= 0 \
				or resident_trace_layer.get_cell_source_id(cell) >= 0:
			continue
		var center := (Vector2(cell) + Vector2(0.5, 0.5)) * TILE_SIZE
		var occupied := false
		for resident: Variant in residents:
			if is_instance_valid(resident) and center.distance_to(resident.position) < 20.0:
				occupied = true
				break
		if occupied:
			continue
		var atlas_source := 0 if (cell.x + cell.y) % 2 == 0 else 1
		var atlas_cell := Vector2i(2, 6) if atlas_source == 0 else Vector2i(10, LOCAL_PROPS_ROW)
		flower_stewardship_layer.set_cell(cell, atlas_source, atlas_cell)
		var source := flower_stewardship_layer.tile_set.get_source(atlas_source) as TileSetAtlasSource
		var cast_key := "flower:%d:%d" % [cell.x, cell.y]
		_register_daylight_cast(source.texture,
			Rect2(Vector2(atlas_cell * TILE_SIZE), Vector2.ONE * TILE_SIZE),
			Vector2(cell * TILE_SIZE) + Vector2(16, 28), Vector2(-16, -25),
			cast_key)
		next_flower_cast_keys.append(cast_key)
	for cast_key in flower_cast_keys:
		if not next_flower_cast_keys.has(cast_key):
			_unregister_daylight_cast(cast_key)
	flower_cast_keys = next_flower_cast_keys

func _flower_stewardship_cell_is_clear(cell: Vector2i, trails: TileMapLayer,
		brook: TileMapLayer, landmarks: TileMapLayer, floor_details: TileMapLayer,
		forest: TileMapLayer, old_growth: TileMapLayer, state_layer: TileMapLayer) -> bool:
	if not FLOWER_OPENING_BOUNDS.has_point(cell):
		return false
	for route in [trails, brook]:
		if route.get_cell_source_id(cell) >= 0:
			return false
	for static_layer in [landmarks, floor_details, forest, old_growth, state_layer]:
		if static_layer.get_cell_source_id(cell) >= 0:
			return false
	return true

func _set_state_tile(cell: Vector2i, column: int, visible_state: bool) -> void:
	if visible_state:
		state_tiles.set_cell(cell, 0, Vector2i(column, 7))
	else:
		state_tiles.erase_cell(cell)

func _stamp(layer: TileMapLayer, cell: Vector2i, atlas_origin: Vector2i, size: Vector2i, source := 0) -> void:
	for y in range(size.y):
		for x in range(size.x):
			var offset := Vector2i(x, y)
			layer.set_cell(cell + offset, source, atlas_origin + offset)

func _add_layer(layer_name: String) -> TileMapLayer:
	var layer := TileMapLayer.new()
	layer.name = layer_name
	layer.tile_set = shadowless_tile_set
	layer.collision_enabled = false
	layer.navigation_enabled = false
	add_child(layer)
	return layer

func _paint_routes(layer: TileMapLayer, routes: Array, atlas_row: int) -> void:
	var connections: Dictionary[Vector2i, int] = {}
	for route: Array in routes:
		for i in range(1, route.size()):
			var from: Vector2i = route[i - 1]
			var to: Vector2i = route[i]
			var direction := DIRECTIONS.find(to - from)
			connections[from] = connections.get(from, 0) | (1 << direction)
			connections[to] = connections.get(to, 0) | (1 << ((direction + 2) % 4))
	for cell: Vector2i in connections:
		if BOUNDS.has_point(cell):
			layer.set_cell(cell, 0, Vector2i(connections[cell], atlas_row))

static func _grass_atlas_cell(cell: Vector2i) -> Vector2i:
	# The atlas has authored base grass in columns 0–3, deep shade in 4–7,
	# and warmer olive grass in 8–11. An irregular, stable edge keeps region
	# palettes from reading as colored rectangles on the full map.
	var family_start := 0
	for region: Dictionary in REGIONS:
		var bounds: Rect2i = region.bounds
		if not _inside_region_shape(bounds, cell):
			continue
		match str(region.id):
			"deep_forest", "fern_marsh":
				family_start = 4
			"birch_grove", "flower_opening", "mushroom_hollow":
				family_start = 8
			"fernlight_grove":
				family_start = 8 if cell.x >= 40 else 0
			"moonlit_clearing":
				family_start = 0
			"rocky_ridge":
				family_start = 4
			"glade", "pond":
				family_start = 0
		return Vector2i(family_start + absi(hash(cell)) % 4, 0)
	return Vector2i(absi(hash(cell)) % 4, 0)

func _paint_berry_thicket_ground() -> void:
	if _berry_thicket_ground_texture == null:
		_berry_thicket_ground_texture = ImageTexture.create_from_image(_berry_thicket_ground_image())
	var ground := Sprite2D.new()
	ground.name = "BerryThicketGround"
	ground.centered = false
	ground.position = Vector2(BERRY_THICKET_GROUND_BOUNDS.position * TILE_SIZE)
	ground.texture = _berry_thicket_ground_texture
	ground.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(ground)

static func _berry_thicket_ground_image() -> Image:
	var source := TILE_SET.get_source(0) as TileSetAtlasSource
	var atlas := source.texture.get_image()
	var size := BERRY_THICKET_GROUND_BOUNDS.size * TILE_SIZE
	var image := Image.create_empty(size.x, size.y, false, Image.FORMAT_RGBA8)
	var noise := FastNoiseLite.new()
	noise.seed = BERRY_THICKET_NOISE_SEED
	noise.frequency = 0.42
	var center := Vector2(BERRY_THICKET_BOUNDS.position) + Vector2(BERRY_THICKET_BOUNDS.size) * 0.5
	var radii := Vector2(BERRY_THICKET_BOUNDS.size) * 0.46
	for y in range(0, size.y, 2):
		for x in range(0, size.x, 2):
			var pixel := Vector2i(x, y)
			var point := Vector2(BERRY_THICKET_GROUND_BOUNDS.position) + (Vector2(pixel) + Vector2.ONE) / TILE_SIZE
			var cell := Vector2i(floori(point.x), floori(point.y))
			var offset := (point - center) / radii
			var warp := noise.get_noise_2dv(point) * 0.12
			var weight := smoothstep(0.0, 0.62, 1.10 - offset.length_squared() + warp)
			var tile := Vector2i(_grass_atlas_cell(cell).x * TILE_SIZE, 0)
			var local := Vector2i(x % TILE_SIZE, y % TILE_SIZE)
			for dy in 2:
				for dx in 2:
					var offset_pixel := Vector2i(dx, dy)
					var sample := tile + local + offset_pixel
					var grass := atlas.get_pixelv(sample)
					image.set_pixelv(pixel + offset_pixel, grass.lerp(grass * BERRY_THICKET_TINT, weight))
	return image

func _paint_rocky_ridge_ground() -> void:
	if _rocky_ridge_ground_texture == null:
		_rocky_ridge_ground_texture = ImageTexture.create_from_image(_rocky_ridge_ground_image())
	var ground := Sprite2D.new()
	ground.name = "RockyRidgeGround"
	ground.centered = false
	ground.position = Vector2(ROCKY_RIDGE_GROUND_BOUNDS.position * TILE_SIZE)
	ground.texture = _rocky_ridge_ground_texture
	ground.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(ground)

static func _rocky_ridge_ground_image() -> Image:
	var source := TILE_SET.get_source(0) as TileSetAtlasSource
	var atlas := source.texture.get_image()
	var size := ROCKY_RIDGE_GROUND_BOUNDS.size * TILE_SIZE
	var image := Image.create_empty(size.x, size.y, false, Image.FORMAT_RGBA8)
	var noise := FastNoiseLite.new()
	noise.seed = ROCKY_RIDGE_NOISE_SEED
	noise.frequency = 0.36
	var center := Vector2(ROCKY_RIDGE_BOUNDS.position) + Vector2(ROCKY_RIDGE_BOUNDS.size) * 0.5
	var radii := Vector2(ROCKY_RIDGE_BOUNDS.size) * 0.46
	for y in range(0, size.y, 2):
		for x in range(0, size.x, 2):
			var pixel := Vector2i(x, y)
			var point := Vector2(ROCKY_RIDGE_GROUND_BOUNDS.position) + (Vector2(pixel) + Vector2.ONE) / TILE_SIZE
			var cell := Vector2i(floori(point.x), floori(point.y))
			var offset := (point - center) / radii
			var warp := noise.get_noise_2dv(point) * 0.14
			var weight := smoothstep(0.0, 0.62, 1.10 - offset.length_squared() + warp)
			var tile := Vector2i(absi(hash(cell)) % 4 * TILE_SIZE, 0)
			var local := Vector2i(x % TILE_SIZE, y % TILE_SIZE)
			for dy in 2:
				for dx in 2:
					var offset_pixel := Vector2i(dx, dy)
					var sample := tile + local + offset_pixel
					var grass := atlas.get_pixelv(sample)
					image.set_pixelv(pixel + offset_pixel, grass.lerp(grass * ROCKY_RIDGE_TINT, weight))
	return image

func _paint_moonlit_clearing_ground() -> void:
	if _moonlit_clearing_ground_texture == null:
		_moonlit_clearing_ground_texture = ImageTexture.create_from_image(_moonlit_clearing_ground_image())
	var ground := Sprite2D.new()
	ground.name = "MoonlitClearingGround"
	ground.centered = false
	ground.position = Vector2(MOONLIT_CLEARING_GROUND_BOUNDS.position * TILE_SIZE)
	ground.texture = _moonlit_clearing_ground_texture
	ground.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(ground)

static func _moonlit_clearing_ground_image() -> Image:
	var source := TILE_SET.get_source(0) as TileSetAtlasSource
	var atlas := source.texture.get_image()
	var size := MOONLIT_CLEARING_GROUND_BOUNDS.size * TILE_SIZE
	var image := Image.create_empty(size.x, size.y, false, Image.FORMAT_RGBA8)
	var noise := FastNoiseLite.new()
	noise.seed = MOONLIT_CLEARING_NOISE_SEED
	noise.frequency = 0.34
	var center := Vector2(MOONLIT_CLEARING_BOUNDS.position) + Vector2(MOONLIT_CLEARING_BOUNDS.size) * 0.5
	var radii := Vector2(MOONLIT_CLEARING_BOUNDS.size) * 0.46
	for y in range(0, size.y, 2):
		for x in range(0, size.x, 2):
			var pixel := Vector2i(x, y)
			var point := Vector2(MOONLIT_CLEARING_GROUND_BOUNDS.position) + (Vector2(pixel) + Vector2.ONE) / TILE_SIZE
			var cell := Vector2i(floori(point.x), floori(point.y))
			var offset := (point - center) / radii
			var warp := noise.get_noise_2dv(point) * 0.14
			var weight := smoothstep(0.0, 0.62, 1.10 - offset.length_squared() + warp)
			if not MOONLIT_CLEARING_BOUNDS.has_point(cell):
				weight = 0.0
			var tile := Vector2i(_grass_atlas_cell(cell).x * TILE_SIZE, 0)
			var local := Vector2i(x % TILE_SIZE, y % TILE_SIZE)
			for dy in 2:
				for dx in 2:
					var offset_pixel := Vector2i(dx, dy)
					var sample := tile + local + offset_pixel
					var grass := atlas.get_pixelv(sample)
					image.set_pixelv(pixel + offset_pixel, grass.lerp(grass * MOONLIT_CLEARING_TINT, weight))
	return image

func _paint_deep_forest_ground() -> void:
	if _deep_forest_ground_texture == null:
		_deep_forest_ground_texture = ImageTexture.create_from_image(_deep_forest_ground_image())
	var ground := Sprite2D.new()
	ground.name = "DeepForestGround"
	ground.centered = false
	ground.position = Vector2(DEEP_FOREST_GROUND_BOUNDS.position * TILE_SIZE)
	ground.texture = _deep_forest_ground_texture
	add_child(ground)

static func _deep_forest_ground_image() -> Image:
	var source := TILE_SET.get_source(0) as TileSetAtlasSource
	var atlas := source.texture.get_image()
	var size := DEEP_FOREST_GROUND_BOUNDS.size * TILE_SIZE
	var image := Image.create_empty(size.x, size.y, false, Image.FORMAT_RGBA8)
	var noise := _deep_forest_noise()
	var forest_radii := Vector2(DEEP_FOREST_BOUNDS.size) * 0.5
	var forest_center := Vector2(DEEP_FOREST_BOUNDS.position) + forest_radii
	# Sample the mask in small pixel clusters while retaining the atlas's native grass marks.
	for y in range(0, size.y, 2):
		for x in range(0, size.x, 2):
			var pixel := Vector2i(x, y)
			var point := Vector2(DEEP_FOREST_GROUND_BOUNDS.position) + (Vector2(pixel) + Vector2.ONE) / TILE_SIZE
			var cell := Vector2i(floori(point.x), floori(point.y))
			var warp := _woodland_warp(point, noise)
			var shade := _woodland_weight(point, forest_center, forest_radii, warp)
			var tint := Color.WHITE
			for pocket: Dictionary in DEEP_FOREST_POCKETS:
				var weight := _woodland_weight(point, pocket.center, pocket.radii, warp)
				tint = tint.lerp(pocket.tint, weight)
				shade = maxf(shade, weight)
			var tile := Vector2i(absi(hash(cell)) % 4 * TILE_SIZE, 0)
			var local := Vector2i(x % TILE_SIZE, y % TILE_SIZE)
			for dy in 2:
				for dx in 2:
					var offset := Vector2i(dx, dy)
					var sample := tile + local + offset
					var grass := atlas.get_pixelv(sample)
					var woodland := atlas.get_pixelv(sample + Vector2i(4 * TILE_SIZE, 0)) * tint
					image.set_pixelv(pixel + offset, grass.lerp(woodland, shade))
	return image

static func _deep_forest_floor_column(cell: Vector2i, noise: FastNoiseLite) -> int:
	if not DEEP_FOREST_GROUND_BOUNDS.has_point(cell):
		return -1
	var point := Vector2(cell) + Vector2.ONE * 0.5
	var warp := _woodland_warp(point, noise)
	var strongest := 0.52
	var column := -1
	for pocket: Dictionary in DEEP_FOREST_POCKETS:
		var weight := _woodland_weight(point, pocket.center, pocket.radii, warp)
		if weight > strongest:
			strongest = weight
			column = pocket.floor_column
	return column

static func _deep_forest_noise() -> FastNoiseLite:
	var noise := FastNoiseLite.new()
	noise.seed = DEEP_FOREST_NOISE_SEED
	noise.frequency = 0.48
	return noise

static func _woodland_warp(point: Vector2, noise: FastNoiseLite) -> float:
	return noise.get_noise_2dv(point) * 0.64

static func _woodland_weight(point: Vector2, center: Vector2, radii: Vector2, warp: float) -> float:
	var offset := (point - center) / radii
	return smoothstep(0.0, 0.62, 1.10 - offset.length_squared() + warp)

static func _inside_region_shape(bounds: Rect2i, cell: Vector2i) -> bool:
	if not bounds.has_point(cell):
		return false
	var center := Vector2(bounds.position) + Vector2(bounds.size) * 0.5
	var radius := Vector2(bounds.size) * 0.5
	var offset := (Vector2(cell) + Vector2.ONE * 0.5 - center) / radius
	var wave := sin(float(cell.x) * 0.63) * 0.08 + cos(float(cell.y) * 0.57) * 0.07
	var fleck := float(absi(hash(cell)) % 100) / 100.0 * 0.08 - 0.04
	return offset.length_squared() <= 1.0 + wave + fleck
