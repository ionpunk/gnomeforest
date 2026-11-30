extends SceneTree

# The baked rivers and pond (scripts/glade_water.gd, tools/water/bake_water.gd): the art matches the
# geometry, water blocks walking except at fords and bridges, and the logical Brook layer follows it.

const WORLD := preload("res://scripts/world.gd")
const WATER := preload("res://scripts/glade_water.gd")
const TERRAIN := preload("res://scripts/glade_terrain.gd")

var failed := 0

func _initialize() -> void:
	await process_frame
	_check_bake()
	await _check_world()
	print("Water smoke: %d failed" % failed)
	quit(1 if failed > 0 else 0)

func _check_bake() -> void:
	var index := WATER.index()
	check(int(index.get("geometry_hash", 0)) == WATER.geometry_hash(),
		"the baked water matches glade_water.gd (re-run tools/water/bake_water.gd after editing it)")
	var frames := 0
	for i in WATER.FRAME_COUNT:
		if ResourceLoader.exists(WATER.FRAME_PATH % i):
			frames += 1
	check(frames == WATER.FRAME_COUNT, "all %d animation frames are baked" % WATER.FRAME_COUNT)
	check(WATER.mask() != null and WATER.mask().get_size() == Vector2i(TERRAIN.WORLD_BOUNDS.size),
		"the mask covers the whole map")
	var on_line := true
	for river: Dictionary in WATER.RIVERS:
		for raw: Vector2 in river.points:
			var point: Vector2 = raw * WATER.TILE
			if TERRAIN.WORLD_BOUNDS.grow(-2.0).has_point(point):
				var kind := WATER.kind_at(point)
				on_line = on_line and (kind == river.kind or kind == WATER.Kind.POND)
	check(on_line, "every river's centre line is water of its kind")
	check(WATER.kind_at(Vector2(25.6, -11.8) * 32.0) == WATER.Kind.RAPIDS
		and WATER.kind_at(Vector2(45.0, 8.0) * 32.0) == WATER.Kind.CALM
		and WATER.kind_at(Vector2(824, 60)) == WATER.Kind.POND
		and WATER.kind_at(Vector2(200, 300)) == WATER.Kind.LAND, "rapids, channel, pond and land are told apart")
	var bank: Array = index.get("bank", [])
	var bank_ok := bank.size() > 40
	for spot: Array in bank:
		var point := Vector2(float(spot[1]), float(spot[2]))
		var near_water := false
		for offset: Vector2 in [Vector2(3, 0), Vector2(-3, 0), Vector2(0, 3), Vector2(0, -3)]:
			near_water = near_water or WATER.contains_water(point + offset)
		bank_ok = bank_ok and not WATER.contains_water(point) and near_water 			and str(spot[0]) in ["roots", "tangle", "stones", "ferns", "reeds"]
	check(bank_ok, "%d bank-art spots sit on dry land right at the water's edge" % bank.size())
	# The rivers connect: walking the mask from the top edge reaches the pond, the east edge and the
	# south edge without leaving the water.
	var reached := _flood(Vector2i(Vector2(25.6, -12.8) * 32.0))
	check(reached.has("pond") and reached.has("east") and reached.has("south"),
		"one connected watercourse runs from the upper edge through the pond to the east and south edges")

func _flood(start: Vector2i) -> Dictionary:
	var mask := WATER.mask()
	var origin := Vector2i(WATER.world_origin())
	var seen := {}
	var found := {}
	var queue: Array[Vector2i] = [start - origin]
	seen[queue[0]] = true
	var steps := 0
	while not queue.is_empty() and steps < 600000:
		steps += 1
		var p: Vector2i = queue.pop_back()
		var world_point := Vector2(p + origin)
		if WATER.kind_at(world_point) == WATER.Kind.POND:
			found["pond"] = true
		if p.x >= mask.get_width() - 2:
			found["east"] = true
		if p.y >= mask.get_height() - 2:
			found["south"] = true
		for d: Vector2i in [Vector2i(2, 0), Vector2i(-2, 0), Vector2i(0, 2), Vector2i(0, -2)]:
			var q := p + d
			if q.x < 0 or q.y < 0 or q.x >= mask.get_width() or q.y >= mask.get_height() or seen.has(q):
				continue
			if mask.get_pixel(q.x, q.y).r > 0.0:
				seen[q] = true
				queue.append(q)
	return found

func _check_world() -> void:
	var directory := "user://water-smoke-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var world := WORLD.new()
	root.add_child(world)
	world.open_world(directory, false)
	var water := world.get_node("Terrain/Water")
	check(water != null and water.chunks.size() > 20, "the terrain draws the baked water chunks")
	var before: int = water.frame
	for i in 12:
		water._process(1.0 / WATER.FPS)
	check(water.frame != before or water.frames.size() == 1, "the water animates through its frames")
	var brook := world.terrain.get_node("Brook") as TileMapLayer
	var crossings := WATER.crossing_cells()
	var brook_ok := brook.get_used_cells().size() > 60 and not brook.visible
	for cell: Vector2i in crossings:
		brook_ok = brook_ok and brook.get_cell_source_id(cell) < 0
	check(brook_ok, "the hidden Brook layer marks river cells but leaves fords and bridges free")
	var crossing_walkable := true
	for cell: Vector2i in crossings:
		var centre := Vector2(cell * 32) + Vector2(16, 16)
		crossing_walkable = crossing_walkable and not world.map_grid.is_point_solid(world._cell(centre))
	check(crossing_walkable, "every ford and bridge cell can be walked")
	check(world.map_grid.is_point_solid(world._cell(Vector2(25.6, -11.0) * 32.0))
		and world.map_grid.is_point_solid(world._cell(Vector2(45.0, 8.0) * 32.0))
		and world.map_grid.is_point_solid(world._cell(Vector2(12.4, 26.4) * 32.0)),
		"rapids, channel and brook water block walking")
	var west := Vector2(22, -6) * 32.0 + Vector2(16, 16)
	var east := Vector2(28, -6) * 32.0 + Vector2(16, 16)
	var over_bridge := world.map_grid.get_point_path(world._cell(west), world._cell(east))
	check(over_bridge.size() > 1, "the ridge trail crosses the rapids by the bridge")
	var dry_landmarks := true
	for key: String in WORLD.LANDMARKS:
		if WATER.contains_water(WORLD.LANDMARKS[key]) and key != "pond_water":
			dry_landmarks = false
			print("landmark in water: ", key)
	check(dry_landmarks, "no landmark stands in the water")
	world.free()

func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failed += 1
		push_error("FAIL " + label)
