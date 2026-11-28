extends SceneTree

const GLADE := preload("res://glade.tscn")
const MAP := preload("res://scripts/glade_minimap.gd")
const TERRAIN := preload("res://scripts/glade_terrain.gd")
const INTERIOR_TILES := {
	"glade": Vector2(6, 4), "deep_forest": Vector2(-12, 5), "mushroom_hollow": Vector2(-12, -7),
	"berry_thicket": Vector2(-12, 17),
	"rocky_ridge": Vector2(33, -8), "fernlight_grove": Vector2(48, -7),
	"moonlit_clearing": Vector2(29, 24),
	"birch_grove": Vector2(8, -6),
	"flower_opening": Vector2(10, 13), "fern_marsh": Vector2(18, 13), "pond": Vector2(23, 3),
	"lanternfold": Vector2(44, 7), "dewmeadow": Vector2(7, 22),
}

var failed := 0
var requested: Array[Vector2] = []

func _initialize() -> void:
	await process_frame
	if not await _check_minimap():
		failed += 1
	print("Minimap region smoke: %d failed" % failed)
	quit(1 if failed > 0 else 0)

func _check_minimap() -> bool:
	var glade := GLADE.instantiate()
	root.add_child(glade)
	await process_frame
	var map: GladeMinimap = glade.minimap
	check(MAP.REGION_LAYOUT.size() == TERRAIN.REGIONS.size(), "every terrain region has a minimap layout")
	var inner := map._inner_rect()
	var bounds: Rect2 = TERRAIN.WORLD_BOUNDS
	var label_rects: Dictionary[String, Rect2] = {}
	var label_outline_collisions: Array[String] = []
	for region: Dictionary in TERRAIN.REGIONS:
		var region_id: String = region.id
		var name: String = region.name
		var outline := map._region_polygon(region_id, inner)
		var point: Vector2 = INTERIOR_TILES[region_id] * TERRAIN.TILE_SIZE
		var map_point := map._map_point(point, bounds, inner)
		check(outline.size() > 4 and not Geometry2D.triangulate_polygon(outline).is_empty()
			and Geometry2D.is_point_in_polygon(map_point, outline), "%s has a valid irregular outline over its region" % name)
		var caption := map._region_label_rect(region, inner)
		var label_tile: Vector2 = MAP.REGION_LAYOUT[region_id].label
		var label_center := map._map_point(label_tile * TERRAIN.TILE_SIZE, bounds, inner)
		check(not name.is_empty() and caption.size.x > 0.0 and inner.encloses(caption),
			"%s caption fits inside the normal minimap" % name)
		check(Geometry2D.is_point_in_polygon(label_center, outline), "%s caption is centered within its region" % name)
		for other: String in label_rects:
			check(not caption.intersects(label_rects[other]), "%s caption is separate from %s" % [name, other])
		label_rects[name] = caption
		for other_region: Dictionary in TERRAIN.REGIONS:
			if other_region.id == region_id:
				continue
			var other_outline := map._region_polygon(other_region.id, inner)
			for index in other_outline.size():
				var start: Vector2 = other_outline[index]
				var end: Vector2 = other_outline[(index + 1) % other_outline.size()]
				if _segment_crosses_rect(start, end, caption.grow(2.5)):
					label_outline_collisions.append("%s / %s" % [name, other_region.name])
	check(label_outline_collisions.is_empty(), "captions clear all drawn region outlines %s" % str(label_outline_collisions))
	map.map_requested.connect(_record_request)
	var pond_point := Vector2(23, 3) * TERRAIN.TILE_SIZE
	var pond_map_point := map._map_point(pond_point, bounds, inner)
	var pointer := InputEventMouseButton.new()
	pointer.button_index = MOUSE_BUTTON_LEFT
	pointer.pressed = true
	pointer.position = pond_map_point
	map._gui_input(pointer)
	await create_timer(0.4).timeout
	check(requested.size() == 1 and requested[0].is_equal_approx(pond_point)
		and glade.camera.position.is_equal_approx(pond_point), "clicking inside the pond focuses the real camera")
	var drag := InputEventMouseMotion.new()
	drag.button_mask = MOUSE_BUTTON_MASK_LEFT
	var western_point := Vector2(-6, 7) * TERRAIN.TILE_SIZE
	drag.position = map._map_point(western_point, bounds, inner)
	map._gui_input(drag)
	await create_timer(0.4).timeout
	check(requested.size() == 2 and requested[1].is_equal_approx(western_point)
		and glade.camera.position.is_equal_approx(western_point), "dragging across region outlines keeps panning the real camera")
	pointer.pressed = false
	map._gui_input(pointer)
	map._gui_input(drag)
	check(requested.size() == 2, "releasing the minimap drag stops map requests")
	glade.free()
	return true

func _record_request(point: Vector2) -> void:
	requested.append(point)

func _segment_crosses_rect(start: Vector2, end: Vector2, rect: Rect2) -> bool:
	if rect.has_point(start) or rect.has_point(end):
		return true
	var corners: Array[Vector2] = [rect.position, Vector2(rect.end.x, rect.position.y), rect.end,
		Vector2(rect.position.x, rect.end.y)]
	for index in corners.size():
		var intersection: Variant = Geometry2D.segment_intersects_segment(start, end,
			corners[index], corners[(index + 1) % corners.size()])
		if intersection != null:
			return true
	return false

func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failed += 1
		push_error("FAIL " + label)
