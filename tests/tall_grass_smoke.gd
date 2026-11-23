extends SceneTree

const WORLD := preload("res://scripts/world.gd")
const GRASS := preload("res://scripts/tall_grass.gd")

var failed := 0

func _initialize() -> void:
	await process_frame
	var directory := "user://tall-grass-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var world: GladeWorld = WORLD.new()
	root.add_child(world)
	world.open_world(directory, false)
	await process_frame
	var grass: GladeTallGrass = world.terrain.tall_grass
	check(grass.patch_cells.size() >= 6 and grass.patch_cells.size() <= 12,
		"short grass populates a bounded number of clear-floor patches")
	check(grass.patch_sprites.size() == grass.patch_cells.size(),
		"every deterministic grass patch has one visual sprite")
	var route_layer := world.terrain.get_node("Trails") as TileMapLayer
	var floor_layer := world.terrain.get_node("ForestFloor") as TileMapLayer
	var brook_layer := world.terrain.get_node("Brook") as TileMapLayer
	var landmark_layer := world.terrain.get_node("Landmarks") as TileMapLayer
	for cell in grass.patch_cells:
		check(route_layer.get_cell_source_id(cell) < 0 and floor_layer.get_cell_source_id(cell) < 0
			and brook_layer.get_cell_source_id(cell) < 0 and landmark_layer.get_cell_source_id(cell) < 0,
			"grass stays on unoccupied ground away from trails and landmarks at %s" % cell)
	for child in grass.get_children():
		check(child is Sprite2D and not child is CollisionObject2D,
			"grass visuals are sprites with no movement-blocking collision")
	var path_before: PackedVector2Array = world.map_grid.get_point_path(
		world._cell(GladeWorld.LANDMARKS.home), world._cell(GladeWorld.LANDMARKS.garden))
	check(not path_before.is_empty(), "the resident can reach the garden with grass present")
	var sprite: Sprite2D = grass.patch_sprites[0]
	var resident: GladeResident = world.cast[0]
	var route_cell := Vector2i.ZERO
	for direction: Vector2i in GRASS.DIRECTIONS:
		if route_layer.get_cell_source_id(grass.patch_cells[0] + direction) >= 0:
			route_cell = grass.patch_cells[0] + direction
			break
	var route_position := Vector2(route_cell * 32) + Vector2(16, 16)
	resident.position = route_position + Vector2(-80, 0)
	grass._process(0.4)
	resident.position = route_position
	grass._process(0.016)
	check(sprite.frame == GRASS.BRUSHED_FRAME, "a resident passing on the adjacent trail brushes a grass patch aside")
	check(world.terrain.z_index + grass.z_index + sprite.z_index < resident.z_index,
		"grass animates underneath residents instead of obscuring their sprites")
	resident.position = route_position + Vector2(-80, 0)
	grass._process(GRASS.RECOVERY_DELAY)
	check(sprite.frame == GRASS.RECOVERING_FRAME, "brushed grass eases into a short recovery pose")
	grass._process(GRASS.RECOVERY_TIME)
	check(sprite.frame == 0 and grass._state[0] == GRASS.PatchState.IDLE,
		"grass returns to its idle cycle after the resident passes")
	var saved_spot := sprite.global_position
	resident.spot = saved_spot
	resident.position = saved_spot
	check(world.persist(), "save resident position while visiting a grass patch")
	var reopened: GladeWorld = WORLD.new()
	root.add_child(reopened)
	reopened.open_world(directory, false)
	await process_frame
	check(reopened.cast[0].spot == saved_spot, "the resident reopens at their saved grass-patch position")
	check(reopened.terrain.tall_grass.patch_cells == grass.patch_cells,
		"grass placement stays deterministic after reopening")
	var path_after: PackedVector2Array = reopened.map_grid.get_point_path(
		reopened._cell(GladeWorld.LANDMARKS.home), reopened._cell(GladeWorld.LANDMARKS.garden))
	check(path_after == path_before, "saving and reopening preserves the unobstructed route")
	print("Tall grass smoke: %d failed" % failed)
	quit(1 if failed > 0 else 0)

func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failed += 1
		push_error("FAIL " + label)
