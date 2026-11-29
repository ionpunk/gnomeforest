class_name GladeTallGrass
extends Node2D

signal resident_brushed(world_position: Vector2)

const TERRAIN := preload("res://scripts/glade_terrain.gd")
const TALL_GRASS_SHEET := preload("res://art/tall_grass.png")
const PATCH_ZONES: Array[Rect2i] = [
	Rect2i(-15, -5, 8, 13),
	Rect2i(1, -12, 13, 8),
	Rect2i(2, 1, 9, 7),
	Rect2i(4, 10, 9, 6),
	Rect2i(12, 8, 10, 9),
	Rect2i(20, -4, 10, 9),
]
const PATCHES_PER_ZONE := 2
const BRUSH_RADIUS := 44.0
const BRUSHED_FRAME := 2
const RECOVERING_FRAME := 3
const RECOVERY_DELAY := 0.10
const RECOVERY_TIME := 0.14
const IDLE_FRAME_TIME := 0.34
const DIRECTIONS := [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]

var patch_cells: Array[Vector2i] = []
var patch_sprites: Array[Sprite2D] = []
var _state: Array[int] = []
var _elapsed: Array[float] = []

enum PatchState { IDLE, BRUSHED, RECOVERING }

func initialize(terrain: Node2D) -> void:
	z_index = 0
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var layers := {
		"trails": terrain.get_node("Trails") as TileMapLayer,
		"brook": terrain.get_node("Brook") as TileMapLayer,
		"floor": terrain.get_node("ForestFloor") as TileMapLayer,
		"forest": terrain.get_node("Forest") as TileMapLayer,
		"old_growth": terrain.get_node("OldGrowth") as TileMapLayer,
		"landmarks": terrain.get_node("Landmarks") as TileMapLayer,
		"pond_bank": terrain.get_node("PondBankPlantsAndStones") as TileMapLayer,
	}
	for zone_index in PATCH_ZONES.size():
		var zone: Rect2i = PATCH_ZONES[zone_index]
		var before_count := patch_cells.size()
		for y in range(zone.position.y, zone.end.y):
			for x in range(zone.position.x, zone.end.x):
				if patch_cells.size() - before_count >= PATCHES_PER_ZONE:
					break
				var cell := Vector2i(x, y)
				if not _is_patch_candidate(cell, layers):
					continue
				var variation := absi(hash(cell + Vector2i(zone_index * 31, zone_index * 19)))
				if variation % 4 == 0:
					patch_cells.append(cell)
		if patch_cells.size() - before_count < PATCHES_PER_ZONE:
			for y in range(zone.position.y, zone.end.y):
				for x in range(zone.position.x, zone.end.x):
					if patch_cells.size() - before_count >= PATCHES_PER_ZONE:
						break
					var cell := Vector2i(x, y)
					if _is_patch_candidate(cell, layers) and not patch_cells.has(cell):
						patch_cells.append(cell)
	for cell in patch_cells:
		var sprite := Sprite2D.new()
		sprite.name = "Grass_%d_%d" % [cell.x, cell.y]
		sprite.texture = TALL_GRASS_SHEET
		sprite.hframes = 4
		sprite.frame = 0
		sprite.centered = true
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		sprite.position = Vector2(cell * TERRAIN.TILE_SIZE) + Vector2(16, 25)
		sprite.z_index = 0
		add_child(sprite)
		patch_sprites.append(sprite)
		_state.append(PatchState.IDLE)
		_elapsed.append(0.0)
	set_process(true)

func _is_patch_candidate(cell: Vector2i, layers: Dictionary) -> bool:
	if not TERRAIN.BOUNDS.has_point(cell) or TERRAIN.POND_CLEARING.has_point(cell):
		return false
	for key: String in layers:
		var layer: TileMapLayer = layers[key]
		if layer.get_cell_source_id(cell) >= 0:
			return false
	var trails: TileMapLayer = layers.trails
	var beside_route := false
	for direction: Vector2i in DIRECTIONS:
		if trails.get_cell_source_id(cell + direction) >= 0:
			beside_route = true
			break
	if not beside_route:
		return false
	for landmark: Vector2i in TERRAIN.LANDMARK_CELLS:
		if cell.distance_squared_to(landmark) <= 2:
			return false
	return not Rect2i(3, 1, 3, 3).grow(1).has_point(cell) and not Rect2i(6, 2, 3, 2).grow(1).has_point(cell)

func _process(delta: float) -> void:
	var actors := _resident_list()
	for index in patch_sprites.size():
		var sprite: Sprite2D = patch_sprites[index]
		if _resident_near(sprite.global_position, actors):
			if _state[index] != PatchState.BRUSHED:
				resident_brushed.emit(sprite.global_position)
			_state[index] = PatchState.BRUSHED
			_elapsed[index] = 0.0
			sprite.frame = BRUSHED_FRAME
			continue
		_elapsed[index] += delta
		match _state[index]:
			PatchState.BRUSHED:
				if _elapsed[index] >= RECOVERY_DELAY:
					_state[index] = PatchState.RECOVERING
					_elapsed[index] = 0.0
					sprite.frame = RECOVERING_FRAME
			PatchState.RECOVERING:
				if _elapsed[index] >= RECOVERY_TIME:
					_state[index] = PatchState.IDLE
					_elapsed[index] = 0.0
					sprite.frame = 0
			PatchState.IDLE:
				sprite.frame = 1 if int(_elapsed[index] / IDLE_FRAME_TIME) % 2 == 1 else 0

func _resident_list() -> Array:
	var parent_world := get_parent().get_parent()
	var result: Variant = parent_world.get("cast")
	return result if result is Array else []

func _resident_near(point: Vector2, actors: Array) -> bool:
	for value: Variant in actors:
		var actor := value as GladeResident
		if actor != null and actor.global_position.distance_squared_to(point) <= BRUSH_RADIUS * BRUSH_RADIUS:
			return true
	return false
