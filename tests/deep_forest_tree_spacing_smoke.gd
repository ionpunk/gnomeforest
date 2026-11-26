extends SceneTree

const TERRAIN := preload("res://scripts/glade_terrain.gd")
const CHECK_BOUNDS := Rect2i(-16, 0, 11, 10)

var failures := 0

func _initialize() -> void:
	await process_frame
	var first := await _make_terrain(TERRAIN.DEEP_FOREST_TREE_SEED)
	var same_seed := await _make_terrain(TERRAIN.DEEP_FOREST_TREE_SEED)
	var other_seed := await _make_terrain(4193)
	var anchors := _tree_anchors(first)
	var repeated := _tree_anchors(same_seed)
	var alternate := _tree_anchors(other_seed)
	print("Seed %d anchors: %s; seed 4193 anchors: %s" % [
		TERRAIN.DEEP_FOREST_TREE_SEED, anchors, alternate])
	check(anchors == repeated, "tree layout is stable for the same seed")
	check(anchors != alternate, "a different seed produces a different layout")
	check(anchors.size() >= 4 and anchors.size() <= 18,
		"deep forest retains a readable number of trees")
	var rows: Dictionary[int, bool] = {}
	var columns: Dictionary[int, bool] = {}
	var odd_x := false
	var odd_y := false
	for cell: Vector2i in anchors:
		rows[cell.y] = true
		columns[cell.x] = true
		odd_x = odd_x or posmod(cell.x, 2) != 0
		odd_y = odd_y or posmod(cell.y, 2) != 0
	check(rows.size() >= 5 and columns.size() >= 4,
		"trees occupy varied rows and columns without clustering")
	check(odd_x and odd_y, "tree rows and columns break the repeated two-tile grid")
	for terrain: Node2D in [first, same_seed, other_seed]:
		check(_has_no_overlaps(terrain), "tree stamps do not overlap")
		terrain.free()
	print("Deep forest tree spacing smoke: %d failed" % failures)
	quit(1 if failures > 0 else 0)

func _make_terrain(seed_value: int) -> Node2D:
	var terrain := TERRAIN.new() as Node2D
	terrain.deep_forest_tree_seed = seed_value
	root.add_child(terrain)
	await process_frame
	return terrain

func _tree_anchors(terrain: Node2D) -> Array[Vector2i]:
	var forest := terrain.get_node("Forest") as TileMapLayer
	var anchors: Array[Vector2i] = []
	for cell: Vector2i in forest.get_used_cells():
		if not CHECK_BOUNDS.has_point(cell):
			continue
		if forest.get_cell_source_id(cell) == 0 and forest.get_cell_atlas_coords(cell).y == 3 \
				and forest.get_cell_atlas_coords(cell).x in [6, 8, 10, 12]:
			anchors.append(cell)
	anchors.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return a.y < b.y or (a.y == b.y and a.x < b.x))
	return anchors

func _has_no_overlaps(terrain: Node2D) -> bool:
	var forest := terrain.get_node("Forest") as TileMapLayer
	var occupied: Dictionary[Vector2i, bool] = {}
	for anchor: Vector2i in _tree_anchors(terrain):
		for y in 2:
			for x in 2:
				var cell := anchor + Vector2i(x, y)
				if occupied.has(cell) or forest.get_cell_source_id(cell) < 0:
					return false
				occupied[cell] = true
	return true

func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failures += 1
		push_error("FAIL " + label)
