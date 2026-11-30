extends SceneTree

const WORLD := preload("res://scripts/world.gd")
const TERRAIN := preload("res://scripts/glade_terrain.gd")
const MAP := preload("res://scripts/glade_minimap.gd")

var failed := 0

func _initialize() -> void:
	await process_frame
	_check_hollow()
	print("Mushroom Hollow checks: %d failed" % failed)
	quit(1 if failed > 0 else 0)

func _check_hollow() -> void:
	var directory := ProjectSettings.globalize_path("res://.development/mushroom-hollow-%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(directory)
	var world: GladeWorld = WORLD.new()
	root.add_child(world)
	world.open_world(directory, false)
	var terrain := world.terrain
	var region: Dictionary = {}
	for candidate: Dictionary in TERRAIN.REGIONS:
		if candidate.id == "mushroom_hollow":
			region = candidate
	check(not region.is_empty() and region.name == "Mushroom Hollow"
		and region.bounds == TERRAIN.MUSHROOM_HOLLOW_BOUNDS, "the named hollow stays within the current northwest map bounds")
	check(terrain._inside_region_shape(TERRAIN.MUSHROOM_HOLLOW_BOUNDS, Vector2i(-12, -7))
		and not terrain._inside_region_shape(TERRAIN.MUSHROOM_HOLLOW_BOUNDS, Vector2i(-16, -11)),
		"the ground boundary feathers organically instead of filling the region rectangle")
	var grass := terrain.get_node("Grass") as TileMapLayer
	var hollow_grass: Vector2i = terrain._grass_atlas_cell(Vector2i(-12, -7))
	check(hollow_grass.x >= 8 and hollow_grass.x <= 11 and grass.get_cell_atlas_coords(Vector2i(-12, -7)) == hollow_grass,
		"the hollow uses the authored warm olive grass family")

	var trails := terrain.get_node("Trails") as TileMapLayer
	var floor_details := terrain.get_node("ForestFloor") as TileMapLayer
	var forest := terrain.get_node("Forest") as TileMapLayer
	var old_growth := terrain.get_node("OldGrowth") as TileMapLayer
	var trail_clear: bool = TERRAIN.MUSHROOM_HOLLOW_MAIN_TRAIL.front() == TERRAIN.DEEP_FOREST_TRAIL.back()
	for route: Array in TERRAIN.MUSHROOM_HOLLOW_TRAILS:
		for cell: Vector2i in route:
			trail_clear = trail_clear and trails.get_cell_source_id(cell) == 0
			trail_clear = trail_clear and floor_details.get_cell_source_id(cell) < 0
			trail_clear = trail_clear and forest.get_cell_source_id(cell) < 0
			trail_clear = trail_clear and old_growth.get_cell_source_id(cell) < 0
			var center := Vector2(cell * TERRAIN.TILE_SIZE) + Vector2.ONE * 16.0
			trail_clear = trail_clear and not world.map_grid.is_point_solid(world._cell(center))
	check(trail_clear, "the winding entry and side loop join the deep forest and stay clear and walkable")
	var log_cell := TERRAIN.MUSHROOM_HOLLOW_LOG
	check(_has_unique_log(floor_details.get_parent(), log_cell) or (floor_details.get_cell_source_id(log_cell) == 0
		and floor_details.get_cell_atlas_coords(log_cell) == Vector2i(10, 8)
		and floor_details.get_cell_atlas_coords(log_cell + Vector2i.RIGHT) == Vector2i(11, 8)),
		"the hollow’s log-seat landmark has a log (its own sprite, or the atlas log tiles)")
	var mushroom_count := 0
	var hollow_mushroom_keys: Array[String] = []
	for cell: Vector2i in TERRAIN.MUSHROOM_HOLLOW_PROPS:
		hollow_mushroom_keys.append("mushroom:%d:%d" % [cell.x, cell.y])
	for prop: Dictionary in terrain.prop_feedback.props:
		if prop.kind == &"mushroom" and hollow_mushroom_keys.has(prop.key):
			mushroom_count += 1
	check(mushroom_count == TERRAIN.MUSHROOM_HOLLOW_PROPS.size(),
		"all existing interactive mushroom props appear at their authored hollow positions")

	var destination: Vector2 = TERRAIN.MUSHROOM_HOLLOW_LANDMARK
	var path := world.map_grid.get_point_path(world._cell(WORLD.LANDMARKS.home), world._cell(destination))
	check(not path.is_empty() and path[path.size() - 1] == destination and not world.map_grid.is_point_solid(world._cell(destination)),
		"the resident grid reaches the hollow clearing landmark from home")
	var map := MAP.new()
	root.add_child(map)
	var map_region := map._region_polygon("mushroom_hollow", map._inner_rect())
	var marker := map._map_point(destination, TERRAIN.WORLD_BOUNDS, map._inner_rect())
	check(map_region.size() > 4 and Geometry2D.is_point_in_polygon(marker, map_region),
		"the minimap outlines the hollow and places its landmark marker inside it")
	map.free()

	var resident = world.cast[0]
	for actor in world.cast:
		actor.until = world.minute + 10000
	resident.intent = "brook"
	resident.trail.assign(Array(path).slice(1))
	while not resident.trail.is_empty():
		world.advance()
	check(resident.spot == destination, "an offline resident walks the route into the hollow")
	check(world.persist(), "save a resident at the Mushroom Hollow landmark")
	world.free()
	var reopened: GladeWorld = WORLD.new()
	root.add_child(reopened)
	reopened.open_world(directory, false)
	check(reopened.cast[0].spot == destination
		and reopened.map_grid.get_point_path(reopened._cell(WORLD.LANDMARKS.home), reopened._cell(destination))[-1] == destination,
		"the landmark position and route remain usable after save and reopen")
	reopened.free()
	for path_name in DirAccess.get_files_at(directory):
		DirAccess.remove_absolute(directory.path_join(path_name))
	DirAccess.remove_absolute(directory)

func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failed += 1
		push_error("FAIL " + label)

func _has_unique_log(terrain_node: Node, cell: Vector2i) -> bool:
	for log_prop: Dictionary in terrain_node.log_props:
		if log_prop.cell == cell:
			return true
	return false
