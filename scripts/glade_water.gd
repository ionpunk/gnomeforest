class_name GladeWater
extends RefCounted

# Every body of water in the grove: the pond, the upper rapids that feed it, the west brook and the
# east channel that drain it. The geometry below is the source; tools/water/bake_water.gd turns it
# into a world-sized mask and animated art in art/water/ (re-run it after any edit here, the
# water smoke test checks the hash). At runtime the game only reads the baked mask and frames.
# Method and decisions: docs/knowledge/water-renderer.md.

const POND := preload("res://scripts/glade_pond.gd")
const TILE := 32.0
const MASK_PATH := "res://art/water/water_mask.png"
const INDEX_PATH := "res://art/water/water_chunks.json"
const FRAME_PATH := "res://art/water/water_frame_%d.png"
const FRAME_COUNT := 8
const FPS := 8.0

enum Kind { LAND, POND, CALM, RAPIDS }

# Centre lines in tile units (a cell's centre is x + 0.5), widths in pixels, both read downstream.
# Ends run past the map edge or into the pond so the water joins without a seam.
const RIVERS: Array[Dictionary] = [
	{"id": "upper_rapids", "kind": Kind.RAPIDS, "width": [46.0, 40.0], "points": [
		Vector2(25.6, -14.0), Vector2(25.3, -11.8), Vector2(26.1, -9.6), Vector2(25.4, -7.2),
		Vector2(25.5, -5.5), Vector2(25.9, -4.3), Vector2(25.5, -2.5), Vector2(26.0, -1.2),
		Vector2(26.4, -0.2)]},
	{"id": "west_brook", "kind": Kind.CALM, "width": [22.0, 16.0], "points": [
		Vector2(23.2, 0.0), Vector2(21.8, -1.0), Vector2(20.5, -1.5), Vector2(19.4, -1.6),
		Vector2(18.3, -1.4), Vector2(17.6, -0.8), Vector2(17.2, 0.3), Vector2(16.2, 0.7),
		Vector2(15.3, 1.2), Vector2(14.4, 1.9), Vector2(13.2, 2.5), Vector2(12.1, 3.0),
		Vector2(11.4, 3.9), Vector2(11.6, 5.2), Vector2(11.5, 6.5), Vector2(11.3, 7.8),
		Vector2(11.6, 9.3), Vector2(12.3, 10.6), Vector2(12.5, 11.9), Vector2(13.2, 12.8),
		Vector2(13.6, 14.0), Vector2(13.4, 15.4), Vector2(13.1, 16.6), Vector2(12.5, 17.8),
		Vector2(12.8, 19.2), Vector2(13.5, 20.3), Vector2(12.9, 21.5), Vector2(12.0, 22.6),
		Vector2(11.6, 23.9), Vector2(11.8, 25.2), Vector2(12.4, 26.4), Vector2(12.6, 27.6),
		Vector2(12.5, 30.0)]},
	{"id": "east_channel", "kind": Kind.CALM, "width": [26.0, 18.0], "points": [
		Vector2(29.0, 1.8), Vector2(30.4, 2.6), Vector2(31.4, 3.6), Vector2(31.5, 4.5),
		Vector2(31.4, 5.6), Vector2(31.5, 6.8), Vector2(32.5, 7.45), Vector2(33.5, 7.65),
		Vector2(34.4, 8.3), Vector2(35.3, 8.6), Vector2(36.5, 8.2), Vector2(38.5, 8.5), Vector2(40.0, 8.75),
		Vector2(41.5, 8.6), Vector2(43.5, 8.4), Vector2(45.0, 8.0), Vector2(46.5, 7.85),
		Vector2(48.0, 8.1), Vector2(49.5, 8.6), Vector2(51.0, 8.85), Vector2(52.5, 8.5),
		Vector2(54.0, 8.0), Vector2(55.5, 8.3), Vector2(58.0, 8.4)]},
]

# Where a trail crosses the water. Fords get stepping stones in the baked art; bridges get the
# bridge sprite (glade_route_props.gd). Both stay walkable.
const FORDS: Array[Vector2i] = [Vector2i(20, -2), Vector2i(31, 4), Vector2i(32, 7)]
const BRIDGE_ORIGINS: Array[Vector2i] = [Vector2i(24, -6), Vector2i(24, -3)]

static var _mask: Image
static var _index: Dictionary = {}

static func geometry_hash() -> int:
	return hash(var_to_str([RIVERS, FORDS, BRIDGE_ORIGINS, POND.OUTLINE, POND.SHORE_NOISE]))

# Cells a trail may cross although water covers them: fords and the three cells under each bridge.
static func crossing_cells() -> Dictionary:
	var cells := {}
	for cell: Vector2i in FORDS:
		cells[cell] = true
	for origin: Vector2i in BRIDGE_ORIGINS:
		for dx in 3:
			cells[origin + Vector2i(dx, 0)] = true
	return cells

static func mask() -> Image:
	if _mask == null:
		_mask = Image.load_from_file(ProjectSettings.globalize_path(MASK_PATH))
		if _mask != null and _mask.get_format() != Image.FORMAT_L8:
			_mask.convert(Image.FORMAT_L8)
	return _mask

static func index() -> Dictionary:
	if _index.is_empty() and FileAccess.file_exists(INDEX_PATH):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(INDEX_PATH))
		if parsed is Dictionary:
			_index = parsed
	return _index

# The kind of water at a world point (Kind.LAND when dry or off the map).
static func kind_at(point: Vector2) -> int:
	var image := mask()
	if image == null:
		return Kind.POND if POND.contains_water(point) else Kind.LAND
	var origin: Vector2 = world_origin()
	var x := floori(point.x - origin.x)
	var y := floori(point.y - origin.y)
	if x < 0 or y < 0 or x >= image.get_width() or y >= image.get_height():
		return Kind.LAND
	return roundi(image.get_pixel(x, y).r * 255.0) / 64

static func contains_water(point: Vector2) -> bool:
	return kind_at(point) != Kind.LAND

static func world_origin() -> Vector2:
	var raw: Array = index().get("origin", [-512, -416])
	return Vector2(float(raw[0]), float(raw[1]))

# Cells mostly covered by river water (not the pond), less the crossings: the logical Brook layer.
static func brook_cells() -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for raw: Array in index().get("brook_cells", []):
		cells.append(Vector2i(int(raw[0]), int(raw[1])))
	return cells
