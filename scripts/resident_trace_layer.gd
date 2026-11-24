class_name ResidentTraceLayer
extends TileMapLayer

const TRACE_ATLAS := preload("res://art/resident_traces.png")
const TILE_SIZE := 32
const MAX_AGE_MINUTES := 3 * 1440
const ACTION_ATLAS := {"forage": 0, "graze": 1, "den": 2, "nest": 2}
const SEARCH_OFFSETS := [
	Vector2i.ZERO, Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0),
	Vector2i(1, -1), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(-1, -1),
	Vector2i(0, -2), Vector2i(2, 0), Vector2i(0, 2), Vector2i(-2, 0),
	Vector2i(2, -1), Vector2i(2, 1), Vector2i(1, 2), Vector2i(-1, 2),
	Vector2i(-2, 1), Vector2i(-2, -1), Vector2i(-1, -2), Vector2i(1, -2),
	Vector2i(0, -3), Vector2i(3, 0), Vector2i(0, 3), Vector2i(-3, 0),
	Vector2i(2, -2), Vector2i(2, 2), Vector2i(-2, 2), Vector2i(-2, -2),
]
const BLOCKING_LAYERS := [
	"Trails", "Brook", "ForestFloor", "Forest", "OldGrowth", "SharedPathProject",
	"PondBankPlantsAndStones", "Landmarks", "LandmarkState",
]
const BLOCKED_SPAWNS := [
	Vector2i(4, 3), Vector2i(3, 7), Vector2i(2, 5), Vector2i(18, 13), Vector2i(6, 6),
]
var _atlas_astar_offsets: Dictionary = {}

func _ready() -> void:
	name = "ResidentTraces"
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	modulate = Color(1.0, 1.0, 1.0, 0.76)
	collision_enabled = false
	navigation_enabled = false
	var tile_set_resource := TileSet.new()
	tile_set_resource.tile_size = Vector2i(TILE_SIZE, TILE_SIZE)
	var source := TileSetAtlasSource.new()
	source.texture = TRACE_ATLAS
	source.texture_region_size = Vector2i(TILE_SIZE, TILE_SIZE)
	for atlas_x in range(3):
		source.create_tile(Vector2i(atlas_x, 0))
	tile_set_resource.add_source(source, 0)
	tile_set = tile_set_resource
	var atlas_image := TRACE_ATLAS.get_image()
	for atlas_x in range(3):
		var offsets: Dictionary = {}
		for y in range(TILE_SIZE):
			for x in range(TILE_SIZE):
				if atlas_image.get_pixel(atlas_x * TILE_SIZE + x, y).a <= 0.0:
					continue
				var offset := Vector2i(roundi((x + 0.5) / 8.0), roundi((y + 0.5) / 8.0))
				offsets[offset] = true
		var unique_offsets: Array[Vector2i] = []
		for offset: Vector2i in offsets:
			unique_offsets.append(offset)
		_atlas_astar_offsets[atlas_x] = unique_offsets

func refresh_traces(
	traces: Array[Dictionary], current_minute: int, residents: Array,
	map_grid: AStarGrid2D, visitor_visible: bool, visitor_position: Vector2
) -> void:
	clear()
	var used: Dictionary = {}
	for index in range(traces.size() - 1, -1, -1):
		var trace: Dictionary = traces[index]
		var action: String = str(trace.get("action", ""))
		if not ACTION_ATLAS.has(action):
			continue
		var recorded_minute := int(trace.get("minute", current_minute))
		if current_minute - recorded_minute > MAX_AGE_MINUTES:
			continue
		var raw_location: Variant = trace.get("location", [])
		if not raw_location is Array or raw_location.size() != 2:
			continue
		var location := Vector2(float(raw_location[0]), float(raw_location[1]))
		if not is_finite(location.x) or not is_finite(location.y):
			continue
		var origin := Vector2i(floori(location.x / TILE_SIZE), floori(location.y / TILE_SIZE))
		for offset: Vector2i in SEARCH_OFFSETS:
			var candidate := origin + offset
			var atlas_x: int = ACTION_ATLAS[action]
			if used.has(candidate) or not _cell_is_clear(candidate, atlas_x, residents, map_grid,
					visitor_visible, visitor_position):
				continue
			used[candidate] = true
			set_cell(candidate, 0, Vector2i(atlas_x, 0))
			break

func _cell_is_clear(
	cell: Vector2i, atlas_x: int, residents: Array, map_grid: AStarGrid2D,
	visitor_visible: bool, visitor_position: Vector2
) -> bool:
	var cells_per_tile := Vector2i(roundi(TILE_SIZE / map_grid.cell_size.x),
		roundi(TILE_SIZE / map_grid.cell_size.y))
	var tile_nav_cells := Rect2i(cell * cells_per_tile, cells_per_tile)
	if not map_grid.region.encloses(tile_nav_cells) or BLOCKED_SPAWNS.has(cell):
		return false
	var grid_origin := tile_nav_cells.position
	for offset: Vector2i in _atlas_astar_offsets[atlas_x]:
		if map_grid.is_point_solid(grid_origin + offset):
			return false
	for layer_name: String in BLOCKING_LAYERS:
		var layer := get_parent().get_node_or_null(NodePath(layer_name)) as TileMapLayer
		if layer != null and layer.get_cell_source_id(cell) >= 0:
			return false
	if visitor_visible and _point_in_cell(visitor_position, cell):
		return false
	for resident: Variant in residents:
		if resident is Node2D and _point_in_cell(to_local(resident.global_position), cell):
			return false
	return true

func _point_in_cell(point: Vector2, cell: Vector2i) -> bool:
	var rect := Rect2(Vector2(cell * TILE_SIZE), Vector2(TILE_SIZE, TILE_SIZE))
	return rect.has_point(point)
