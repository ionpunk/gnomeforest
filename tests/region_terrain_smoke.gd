extends SceneTree

const GLADE := preload("res://glade.tscn")

var failures := 0

func _initialize() -> void:
	await process_frame
	var glade := GLADE.instantiate()
	root.add_child(glade)
	await process_frame
	var terrain: Node2D = glade.world.get_node("Terrain")
	var grass := terrain.get_node("Grass") as TileMapLayer
	check(terrain.get_node_or_null("RegionPalettes") == null, "no translucent region overlay is created")
	for sample in [
		{"cell": Vector2i(-12, 5), "range": Vector2i(4, 7), "name": "deep forest"},
		{"cell": Vector2i(8, -6), "range": Vector2i(8, 11), "name": "birch grove"},
		{"cell": Vector2i(10, 13), "range": Vector2i(8, 11), "name": "flower opening"},
		{"cell": Vector2i(18, 13), "range": Vector2i(4, 7), "name": "fern marsh"},
		{"cell": Vector2i(23, 3), "range": Vector2i(0, 3), "name": "pond shore"},
		{"cell": Vector2i(33, -8), "range": Vector2i(4, 7), "name": "rocky ridge"},
		{"cell": Vector2i(48, -7), "range": Vector2i(8, 11), "name": "Fernlight Grove"},
		{"cell": Vector2i(29, 24), "range": Vector2i(0, 3), "name": "moonlit clearing"},
	]:
		var cell: Vector2i = sample.cell
		var range_x: Vector2i = sample.range
		var atlas_x := grass.get_cell_atlas_coords(cell).x
		check(atlas_x >= range_x.x and atlas_x <= range_x.y, "%s uses its authored ground palette" % sample.name)
	var deep_corner := grass.get_cell_atlas_coords(Vector2i(-15, 1)).x
	check(deep_corner <= 3, "organic edge keeps the deep forest palette from filling a rectangular corner")
	var terrain_again: Node2D = load("res://scripts/glade_terrain.gd").new()
	for sample in [
		{"cell": Vector2i(-12, 5), "name": "deep forest"},
		{"cell": Vector2i(8, -6), "name": "birch grove"},
		{"cell": Vector2i(10, 13), "name": "flower opening"},
		{"cell": Vector2i(18, 13), "name": "fern marsh"},
		{"cell": Vector2i(33, -8), "name": "rocky ridge"},
		{"cell": Vector2i(48, -7), "name": "Fernlight Grove"},
		{"cell": Vector2i(29, 24), "name": "moonlit clearing"},
	]:
		var cell: Vector2i = sample.cell
		check(grass.get_cell_atlas_coords(cell) == terrain_again.call("_grass_atlas_cell", cell),
			"%s palette placement is deterministic" % sample.name)
	terrain_again.free()
	glade.free()
	print("Region terrain smoke: %d failed" % failures)
	quit(1 if failures > 0 else 0)

func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failures += 1
		push_error("FAIL " + label)
