extends SceneTree

const WORLD := preload("res://scripts/world.gd")
const TERRAIN := preload("res://scripts/glade_terrain.gd")

var failures := 0
var capture_directory := ""
var capture_camera: Camera2D

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	await process_frame
	var directory := ProjectSettings.globalize_path(
		"res://.development/gnome-132/navigation-%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(directory)
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		capture_directory = args[0]
		DirAccess.make_dir_recursive_absolute(capture_directory)
	_use_cached_ground_test_textures()
	var world: GladeWorld = WORLD.new()
	root.add_child(world)
	world.open_world(directory, false)
	if not capture_directory.is_empty():
		root.size = Vector2i(1200, 760)
		capture_camera = Camera2D.new()
		capture_camera.name = "MovementCaptureCamera"
		world.add_child(capture_camera)
		capture_camera.make_current()
		await process_frame

	_check_collision_sources(world)
	_check_navigation(world)
	await _check_smooth_waypoints(world)
	world.free()
	await process_frame
	await _check_save_and_catch_up(directory)

	print("Resident navigation checks: %d failed" % failures)
	_cleanup(directory)
	quit(1 if failures > 0 else 0)

func _use_cached_ground_test_textures() -> void:
	# This smoke checks movement geometry, not procedural ground art. Reusing a
	# tiny in-memory texture avoids regenerating four large ground images here.
	var image := Image.create_empty(1, 1, false, Image.FORMAT_RGBA8)
	var texture := ImageTexture.create_from_image(image)
	TERRAIN._deep_forest_ground_texture = texture
	TERRAIN._berry_thicket_ground_texture = texture
	TERRAIN._rocky_ridge_ground_texture = texture
	TERRAIN._moonlit_clearing_ground_texture = texture

func _check_collision_sources(world: GladeWorld) -> void:
	var terrain := world.terrain
	var obstacles := terrain.resident_navigation_obstacles()
	check(obstacles.has(TERRAIN.HUT_NAVIGATION_BLOCKER)
		and obstacles.has(TERRAIN.GARDEN_NAVIGATION_BLOCKER),
		"the hut body and raised garden beds are classified as solid")
	check(not _contains_point(obstacles, WORLD.LANDMARKS.home)
		and not _contains_point(obstacles, WORLD.LANDMARKS.garden),
		"the hut doorstep and garden approach remain walkable")
	check(not _contains_point(obstacles, WORLD.LANDMARKS.stump),
		"the meeting stump remains a passable resident destination")

	var tree_count := 0
	var tree_footprints_clear := true
	for prop: Dictionary in terrain.prop_feedback.props:
		if prop.kind != &"tree":
			continue
		tree_count += 1
		var footprint: Rect2 = prop.navigation_footprint
		tree_footprints_clear = tree_footprints_clear and footprint.size == Vector2(96, 96) \
			and obstacles.has(footprint)
	check(tree_count > 0, "old-growth tree props are present for navigation classification")
	check(tree_footprints_clear, "extracted old-growth trees keep their 3 × 3 map footprints")

	var forest := terrain.get_node("Forest") as TileMapLayer
	var evergreen_count := 0
	var evergreen_footprints_clear := true
	for cell: Vector2i in forest.get_used_cells():
		var atlas := forest.get_cell_atlas_coords(cell)
		if forest.get_cell_source_id(cell) != 0 or atlas.y != 3 \
				or atlas.x not in [6, 8, 10, 12]:
			continue
		evergreen_count += 1
		var footprint := Rect2(Vector2(cell * TERRAIN.TILE_SIZE), Vector2(64, 64))
		evergreen_footprints_clear = evergreen_footprints_clear and obstacles.has(footprint)
	check(evergreen_count > 0, "the evergreen layer contributes solid tree footprints")
	check(evergreen_footprints_clear, "evergreens keep their 2 × 2 atlas footprints")

	var old_growth := terrain.get_node("OldGrowth") as TileMapLayer
	var woody_cells := old_growth.get_used_cells()
	var woody_footprints_clear := true
	for cell: Vector2i in woody_cells:
		var footprint := Rect2(Vector2(cell * TERRAIN.TILE_SIZE), Vector2(32, 32))
		woody_footprints_clear = woody_footprints_clear and obstacles.has(footprint)
	check(not woody_cells.is_empty(), "the old-growth layer contains woody debris")
	check(woody_footprints_clear, "old-growth logs and root tangles block their authored cells")

	var floor_details := terrain.get_node("ForestFloor") as TileMapLayer
	var stone_count := 0
	var log_count := 0
	var thicket_count := 0
	var floor_props_clear := true
	for cell: Vector2i in floor_details.get_used_cells():
		var source_id := floor_details.get_cell_source_id(cell)
		var atlas := floor_details.get_cell_atlas_coords(cell)
		var solid_stone := source_id == 1 and atlas.y == 6 and atlas.x in [12, 13, 14]
		var solid_log := source_id == 0 and atlas.y == 8 and atlas.x in [10, 11]
		var solid_thicket := TERRAIN.BERRY_THICKET_BUSHES.has(cell) and source_id == 0
		if solid_stone or solid_log or solid_thicket:
			var footprint := Rect2(Vector2(cell * TERRAIN.TILE_SIZE), Vector2(32, 32)) \
				.grow(TERRAIN.SCENERY_NAVIGATION_CLEARANCE)
			floor_props_clear = floor_props_clear and obstacles.has(footprint)
			stone_count += int(solid_stone)
			log_count += int(solid_log)
			thicket_count += int(solid_thicket)
	check(stone_count > 0 and log_count > 0 and thicket_count > 0,
		"the atlas contains the classified stone, hollow-log, and berry-thicket families")
	check(floor_props_clear, "named stones, hollow logs, and thicket bushes are solid")

	var pond_bank := terrain.get_node("PondBankPlantsAndStones") as TileMapLayer
	var pond_stone_count := 0
	var pond_stones_clear := true
	for cell: Vector2i in pond_bank.get_used_cells():
		var atlas := pond_bank.get_cell_atlas_coords(cell)
		if pond_bank.get_cell_source_id(cell) == 1 and atlas.y == 6 \
				and atlas.x in [12, 13, 14]:
			var footprint := Rect2(Vector2(cell * TERRAIN.TILE_SIZE), Vector2(32, 32)) \
				.grow(TERRAIN.SCENERY_NAVIGATION_CLEARANCE)
			pond_stones_clear = pond_stones_clear and obstacles.has(footprint)
			pond_stone_count += 1
	check(pond_stone_count > 0, "the pond bank contains named stone props")
	check(pond_stones_clear, "pond-bank stones block while its plants remain passable")

	var mushroom_count := 0
	var mushrooms_clear := true
	for prop: Dictionary in terrain.prop_feedback.props:
		if prop.kind != &"mushroom":
			continue
		mushroom_count += 1
		var mushroom_position: Vector2 = (prop.pivot as Node2D).position
		mushrooms_clear = mushrooms_clear and not _contains_point(obstacles, mushroom_position)
	check(mushroom_count > 0, "interactive mushrooms are present as pass-through props")
	check(mushrooms_clear, "interactive mushroom props remain passable")

	for child: Node in terrain.get_children():
		if child is TileMapLayer:
			var layer := child as TileMapLayer
			check(not layer.collision_enabled and not layer.navigation_enabled,
				"%s leaves movement collision to the resident grid" % layer.name)

func _check_navigation(world: GladeWorld) -> void:
	var home := WORLD.LANDMARKS.home
	var grid := world.map_grid
	var obstacles := world.terrain.resident_navigation_obstacles()
	var home_door := world._cell(home)
	var hut_interior := world._cell(Vector2(144, 88))
	var garden_bed := world._cell(Vector2(240, 96))
	var stump := world._cell(WORLD.LANDMARKS.stump)
	check(not grid.is_point_solid(home_door) and grid.is_point_solid(hut_interior),
		"the hut blocks its body but keeps its doorstep open")
	check(not grid.is_point_solid(world._cell(WORLD.LANDMARKS.garden))
		and grid.is_point_solid(garden_bed),
		"garden beds are solid while their reachable approach remains open")
	check(not grid.is_point_solid(stump),
		"residents can still stand together at the meeting stump")
	var authored_routes: Array = TERRAIN.TRAILS.duplicate()
	authored_routes.append(TERRAIN.EAST_TRAIL)
	authored_routes.append_array(TERRAIN.EXTRA_TRAILS)
	var routes_clear := true
	var blocked_route_tiles: Array[Vector2i] = []
	var intentional_building_overlays := 0
	for route: Array in authored_routes:
		for tile: Vector2i in route:
			var route_center := Vector2(tile * TERRAIN.TILE_SIZE) + Vector2(16, 16)
			if grid.is_point_solid(world._cell(route_center)):
				if TERRAIN.HUT_NAVIGATION_BLOCKER.has_point(route_center) \
						or TERRAIN.GARDEN_NAVIGATION_BLOCKER.has_point(route_center):
					intentional_building_overlays += 1
				else:
					routes_clear = false
					blocked_route_tiles.append(tile)
	check(routes_clear and intentional_building_overlays > 0,
		"open authored trail and bridge cells remain passable; only house/garden overlays stay solid: "
		+ str(blocked_route_tiles))

	for key: String in WORLD.LANDMARKS:
		var destination: Vector2 = WORLD.LANDMARKS[key]
		var route := grid.get_point_path(world._cell(home), world._cell(destination))
		check(not route.is_empty(), "landmark remains reachable: " + key)
		check(not _path_crosses_obstacles(route, obstacles),
			"landmark route avoids solid scenery: " + key)
	var regional_destinations := {
		"Mushroom Hollow": TERRAIN.MUSHROOM_HOLLOW_LANDMARK,
		"Berry Thicket": TERRAIN.BERRY_THICKET_LANDMARK,
		"Rocky Ridge": TERRAIN.ROCKY_RIDGE_LANDMARK,
		"Moonlit Clearing": TERRAIN.MOONLIT_CLEARING_LANDMARK,
		"Deep Forest Nest": WORLD.OWL_NEST,
	}
	for label: String in regional_destinations:
		var destination: Vector2 = regional_destinations[label]
		var route := grid.get_point_path(world._cell(home), world._cell(destination))
		check(not route.is_empty(), "regional destination remains reachable: " + label)
		check(not _path_crosses_obstacles(route, obstacles),
			"regional route avoids solid scenery: " + label)

	var hut_route := grid.get_point_path(world._cell(Vector2(200, 40)), home_door)
	check(not hut_route.is_empty() and not _path_crosses_rect(hut_route,
		TERRAIN.HUT_NAVIGATION_BLOCKER),
		"the resident routes around the hut body to its open doorstep")

	var bridge_path := grid.get_point_path(home_door, world._cell(WORLD.LANDMARKS.lookout))
	check(not bridge_path.is_empty(), "the far-bank lookout remains reachable")
	var bridge_path_clear := true
	for point: Vector2 in bridge_path:
		bridge_path_clear = bridge_path_clear \
			and not TERRAIN.HUT_NAVIGATION_BLOCKER.has_point(point) \
			and not TERRAIN.GARDEN_NAVIGATION_BLOCKER.has_point(point)
	check(bridge_path_clear, "the bridge route avoids buildings and garden beds")
	for x in [320, 352, 384]:
		check(not grid.is_point_solid(world._cell(Vector2(x, 192))),
			"the bridge stays passable at x=%d" % x)
	check(grid.is_point_solid(world._cell(Vector2(368, 176))),
		"brook water beside the bridge stays impassable")

	var tree_footprint := Rect2()
	for prop: Dictionary in world.terrain.prop_feedback.props:
		if prop.kind == &"tree":
			tree_footprint = prop.navigation_footprint
			break
	var tree_route := _path_around_obstacle(world, tree_footprint)
	check(not tree_route.is_empty() and not _path_crosses_rect(tree_route, tree_footprint),
		"A* routes around a solid tree footprint")

	var mushrooms := world.terrain.prop_feedback.props.filter(
		func(prop: Dictionary) -> bool: return prop.kind == &"mushroom")
	check(not mushrooms.is_empty() and not _contains_point(obstacles,
		(mushrooms[0].pivot as Node2D).position),
		"mushrooms remain walkable while solid scenery blocks routes")

	var original_route := grid.get_point_path(home_door, stump)
	world.terrain.set_shared_path_stage(3)
	check(grid.get_point_path(home_door, stump) == original_route,
		"decorative shared-path stones and ferns do not change navigation")

	var first: GladeResident = world.cast[0]
	var second: GladeResident = world.cast[1]
	first.spot = WORLD.LANDMARKS.stump
	second.spot = WORLD.LANDMARKS.stump
	first.position = first.spot
	second.position = second.spot
	check(first.position == second.position and not grid.is_point_solid(stump)
		and not grid.get_point_path(world._cell(first.spot), stump).is_empty()
		and not grid.get_point_path(world._cell(second.spot), stump).is_empty(),
		"residents remain non-colliding and may overlap at shared destinations")

func _path_around_obstacle(world: GladeWorld, obstacle: Rect2) -> PackedVector2Array:
	if not obstacle.has_area():
		return PackedVector2Array()
	var start_cell := world._cell(obstacle.position + Vector2(-8, obstacle.size.y * 0.5))
	var end_cell := world._cell(Vector2(obstacle.end.x + 8,
		obstacle.position.y + obstacle.size.y * 0.5))
	var min_cell := world._cell(obstacle.position - Vector2(16, 16))
	var max_cell := world._cell(obstacle.end + Vector2(16, 16))
	var grid := AStarGrid2D.new()
	grid.region = Rect2i(min_cell, max_cell - min_cell + Vector2i.ONE)
	grid.cell_size = Vector2(8, 8)
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	grid.update()
	world._apply_navigation_obstacles(grid, [obstacle])
	return grid.get_point_path(start_cell, end_cell)

func _check_smooth_waypoints(world: GladeWorld) -> void:
	var resident: GladeResident = world.cast[0]
	for actor: GladeResident in world.cast:
		actor.until = world.minute + 10000
	var start := resident.spot
	resident.reset_visual_position()
	resident.intent = "brook"
	check(is_equal_approx(resident.movement_speed() * WORLD.STEP, 8.0),
		"the displayed resident pace keeps the existing cardinal speed as its baseline")
	if not capture_directory.is_empty():
		resident.trail = [start + Vector2(8, 0), start + Vector2(16, 0)]
		resident.advance_trail(WORLD.STEP * 0.5)
		await _capture_movement(resident, "straight")
		resident.spot = start
		resident.position = start
		resident.reset_visual_position()
	resident.trail = [start + Vector2(8, 0)]
	world.advance()
	check(resident.spot == start + Vector2(8, 0) and resident.trail.is_empty()
		and resident.position == resident.spot,
		"a cardinal waypoint completes in one simulation tick")

	resident.spot = start
	resident.position = start
	resident.reset_visual_position()
	var diagonal := start + Vector2(8, 8)
	resident.trail = [diagonal, diagonal + Vector2(8, 0)]
	world.advance()
	check(resident.spot == start and resident.trail.front() == diagonal
		and is_equal_approx(resident.position.distance_to(start), 8.0),
		"a diagonal advances the same world distance as a cardinal tick")
	if not capture_directory.is_empty():
		await _capture_movement(resident, "diagonal")
	resident.step_visual(0.0, 0.3)
	check(resident.position.x > diagonal.x and resident.position.y > diagonal.y - 0.01,
		"render interpolation carries leftover time around a diagonal turn")
	if not capture_directory.is_empty():
		await _capture_movement(resident, "turn")
	world.advance()
	check(resident.position.x > diagonal.x and resident.spot == diagonal
		and not resident.trail.is_empty(),
		"a diagonal turn carries leftover simulation time into the next edge")
	world.advance()
	check(resident.position == resident.spot and resident.spot == diagonal + Vector2(8, 0)
		and resident.trail.is_empty(), "the mixed route reaches its final waypoint without drift")

	var cardinal_route: Array[Vector2] = []
	for step in range(1, 8):
		cardinal_route.append(start + Vector2(step * 8, 0))
	var diagonal_route: Array[Vector2] = []
	for step in range(1, 6):
		diagonal_route.append(start + Vector2(step * 8, step * 8))
	var mixed_route: Array[Vector2] = []
	for step in range(1, 5):
		mixed_route.append(start + Vector2(step * 8, step * 8))
	mixed_route.append(start + Vector2(40, 32))
	var cardinal_ticks := _ticks_for_route(world, resident, cardinal_route, start)
	var diagonal_ticks := _ticks_for_route(world, resident, diagonal_route, start)
	var mixed_ticks := _ticks_for_route(world, resident, mixed_route, start)
	var cardinal_seconds := cardinal_ticks * WORLD.STEP
	var diagonal_seconds := diagonal_ticks * WORLD.STEP
	var mixed_seconds := mixed_ticks * WORLD.STEP
	check(absf(cardinal_seconds - diagonal_seconds) <= WORLD.STEP + 0.001
		and absf(cardinal_seconds - mixed_seconds) <= WORLD.STEP + 0.001,
		"equivalent-distance cardinal, diagonal, and mixed routes finish within one tick")
	resident.spot = start
	resident.position = start
	resident.reset_visual_position()
	resident.trail = [start + Vector2(8, 0)]
	var paused_minute := world.minute
	world._interactive = false
	world._process(WORLD.STEP)
	check(world.minute == paused_minute and resident.spot == start and not resident.trail.is_empty(),
		"pausing freezes route progress")
	world._interactive = true
	world.advance()
	check(resident.spot == start + Vector2(8, 0) and resident.trail.is_empty(),
		"resuming continues at the unchanged cardinal pace")

func _ticks_for_route(world: GladeWorld, resident: GladeResident, route: Array[Vector2], start: Vector2) -> int:
	resident.spot = start
	resident.position = start
	resident.reset_visual_position()
	resident.trail.assign(route)
	var ticks := 0
	while not resident.trail.is_empty() and ticks < 100:
		world.advance()
		ticks += 1
	return ticks

func _capture_movement(resident: GladeResident, label: String) -> void:
	capture_camera.position = resident.position
	capture_camera.force_update_scroll()
	await process_frame
	var path := capture_directory.path_join(label + ".png")
	check(root.get_texture().get_image().save_png(path) == OK, "save %s movement capture" % label)

func _check_save_and_catch_up(directory: String) -> void:
	var world: GladeWorld = WORLD.new()
	root.add_child(world)
	world.open_world(directory, false)
	for actor: GladeResident in world.cast:
		actor.until = world.minute + 10000
	var pip: GladeResident = world.cast[1]
	world._choose(pip, "lookout")
	var saved_route := pip.trail.duplicate()
	var saved_minute: int = world.minute
	check(not saved_route.is_empty() and world.persist(),
		"the moving resident's route and position are saved without visual-only fields")
	var saved := world.journal.read("world")
	check(not saved.actors.himp.has("_visual_target")
		and not saved.actors.himp.has("_visual_step_start"),
		"transient movement interpolation stays out of the save schema")
	world.free()
	await process_frame

	var reopened: GladeWorld = WORLD.new()
	root.add_child(reopened)
	reopened.open_world(directory, false)
	pip = reopened.cast[1]
	# Reopening catches up the real time elapsed since the save (one world minute per step), so the
	# route may already be partly walked; with no catch-up it must be restored exactly.
	var route_kept: bool = pip.trail == saved_route and pip.spot == WORLD.LANDMARKS.clover
	if reopened.minute != saved_minute:
		route_kept = pip.trail.size() <= saved_route.size() 			and (pip.trail.is_empty() or pip.trail.back() == saved_route.back())
	check(route_kept, "save/reopen preserves a current route and its resident position")

	# Simulate an older route saved through the hut before scenery blockers existed.
	var legacy := reopened.journal.read("world")
	var himp_state: Dictionary = legacy.actors.himp
	himp_state.x = 200.0
	himp_state.y = 40.0
	himp_state.intent = "rest"
	himp_state.goal_activity = "Resting at the hut"
	himp_state.goal_target = "home"
	himp_state.trail = [[144.0, 88.0], [144.0, 120.0]]
	legacy.actors.himp = himp_state
	legacy.saved_at = Time.get_unix_time_from_system() + 1.0
	check(reopened.journal.write("world", legacy), "prepare a legacy route through the hut")
	reopened.free()
	await process_frame

	var migrated: GladeWorld = WORLD.new()
	root.add_child(migrated)
	migrated.open_world(directory, false)
	var himp: GladeResident = migrated.cast[0]
	var migrated_route := PackedVector2Array(himp.trail)
	var migrated_target: Vector2 = himp.trail.back() if not himp.trail.is_empty() else Vector2.ZERO
	check(himp.spot == Vector2(200, 40)
		and not _path_crosses_rect(migrated_route, TERRAIN.HUT_NAVIGATION_BLOCKER)
		and migrated_target == WORLD.LANDMARKS.home,
		"an older saved route is re-pathed around new solid scenery without moving the resident")

	var catch_up_route_size := migrated.cast[1].trail.size()
	var catch_up_save := migrated.journal.read("world")
	catch_up_save.saved_at = Time.get_unix_time_from_system() \
		- (float(catch_up_route_size) + 2.2) * WORLD.STEP
	check(migrated.journal.write("world", catch_up_save),
		"age the saved crossing for bounded catch-up travel")
	migrated.free()
	await process_frame

	var caught_up: GladeWorld = WORLD.new()
	root.add_child(caught_up)
	caught_up.open_world(directory, false)
	var returning_pip: GladeResident = caught_up.cast[1]
	check(returning_pip.spot == WORLD.LANDMARKS.lookout and returning_pip.trail.is_empty(),
		"bounded catch-up completes the saved route across the passable bridge")
	caught_up.free()
	await process_frame

func _path_crosses_rect(path: PackedVector2Array, rect: Rect2) -> bool:
	for point: Vector2 in path:
		if rect.has_point(point):
			return true
	return false

func _path_crosses_obstacles(path: PackedVector2Array, obstacles: Array[Rect2]) -> bool:
	for point: Vector2 in path:
		if _contains_point(obstacles, point):
			return true
	return false

func _contains_point(rects: Array[Rect2], point: Vector2) -> bool:
	for rect: Rect2 in rects:
		if rect.has_point(point):
			return true
	return false

func _cleanup(directory: String) -> void:
	if not DirAccess.dir_exists_absolute(directory):
		return
	for file_name: String in DirAccess.get_files_at(directory):
		DirAccess.remove_absolute(directory.path_join(file_name))
	DirAccess.remove_absolute(directory)

func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failures += 1
		push_error("FAIL " + label)
