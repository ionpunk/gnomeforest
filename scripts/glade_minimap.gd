class_name GladeMinimap
extends Control

signal map_requested(world_position: Vector2)

const TERRAIN := preload("res://scripts/glade_terrain.gd")
const MARGIN := 7.0
const REGION_FONT_SIZE := 7
const RESIDENT_COLORS := [Color("#f0c86a"), Color("#e3e2d7"), Color("#bc8c6a"), Color("#76c6a6")]

# Shapes and label anchors are in world tile coordinates. Terrain supplies names and colors.
const REGION_LAYOUT := {
	"glade": {"label": Vector2(2.8, 3.8), "outline": [
		Vector2(1.4, 2.8), Vector2(3.0, 1.1), Vector2(5.1, 0.8), Vector2(8.5, 1.0),
		Vector2(10.2, 2.7), Vector2(9.8, 4.3), Vector2(10.8, 6.2), Vector2(9.7, 8.2),
		Vector2(7.2, 9.5), Vector2(4.0, 9.5), Vector2(2.2, 8.5), Vector2(1.1, 6.1),
	]},
	"deep_forest": {"label": Vector2(-9.0, 5.0), "outline": [
		Vector2(-15.3, 4.4), Vector2(-14.5, 2.2), Vector2(-12.8, 1.4), Vector2(-10.2, 0.9),
		Vector2(-8.0, 1.6), Vector2(-7.5, 3.3), Vector2(-6.1, 4.7), Vector2(-5.8, 6.8),
		Vector2(-7.7, 8.5), Vector2(-10.3, 9.1), Vector2(-13.2, 8.1), Vector2(-14.5, 7.0),
	]},
	"mushroom_hollow": {"label": Vector2(-9.0, -7.0), "outline": [
		Vector2(-16.2, -7.5), Vector2(-15.6, -9.7), Vector2(-13.8, -11.5), Vector2(-11.2, -11.9),
		Vector2(-8.8, -11.0), Vector2(-7.0, -9.1), Vector2(-6.8, -6.4), Vector2(-7.8, -3.8),
		Vector2(-10.2, -2.1), Vector2(-13.1, -2.1), Vector2(-15.4, -3.5), Vector2(-16.1, -5.4),
	]},
	"berry_thicket": {"label": Vector2(-9.5, 19.5), "outline": [
		Vector2(-16.2, 16.2), Vector2(-15.7, 14.2), Vector2(-13.9, 12.8), Vector2(-11.2, 12.3),
		Vector2(-8.5, 12.8), Vector2(-6.9, 14.6), Vector2(-6.5, 17.0), Vector2(-7.4, 19.6),
		Vector2(-9.3, 21.6), Vector2(-12.0, 22.4), Vector2(-14.6, 21.4), Vector2(-16.1, 19.3),
	]},
	"rocky_ridge": {"label": Vector2(31.0, -8.0), "outline": [
		Vector2(26.1, -7.0), Vector2(27.0, -9.8), Vector2(29.6, -11.7), Vector2(33.1, -12.4),
		Vector2(36.4, -11.5), Vector2(38.7, -9.4), Vector2(39.1, -6.8), Vector2(38.0, -4.5),
		Vector2(35.8, -2.9), Vector2(32.2, -2.2), Vector2(29.4, -3.1), Vector2(27.4, -4.8),
	]},
	"fernlight_grove": {"label": Vector2(50.0, -8.0), "outline": [
		Vector2(40.2, -9.8), Vector2(41.0, -11.3), Vector2(43.7, -12.2), Vector2(46.3, -11.9),
		Vector2(49.2, -12.4), Vector2(52.4, -11.4), Vector2(54.8, -9.2), Vector2(55.0, -6.3),
		Vector2(54.4, -3.6), Vector2(52.0, -2.0), Vector2(48.3, -1.4), Vector2(44.9, -2.1),
		Vector2(42.0, -3.5), Vector2(37.2, -6.4),
	]},
	"moonlit_clearing": {"label": Vector2(29.0, 22.5), "outline": [
		Vector2(20.2, 20.2), Vector2(21.1, 17.8), Vector2(23.6, 16.2), Vector2(26.8, 15.6),
		Vector2(29.7, 16.2), Vector2(32.3, 16.0), Vector2(34.8, 17.5), Vector2(36.1, 20.1),
		Vector2(35.7, 23.1), Vector2(34.2, 25.6), Vector2(31.5, 27.5), Vector2(28.2, 28.1),
		Vector2(24.9, 27.5), Vector2(22.5, 25.8), Vector2(20.7, 23.3),
	]},
	"birch_grove": {"label": Vector2(7.0, -6.2), "outline": [
		Vector2(1.3, -7.8), Vector2(3.5, -9.5), Vector2(6.7, -10.3), Vector2(8.1, -9.6),
		Vector2(10.6, -9.8), Vector2(12.1, -8.1), Vector2(12.8, -5.7), Vector2(13.0, -3.3),
		Vector2(11.0, -2.0), Vector2(8.5, -2.4), Vector2(5.9, -3.3), Vector2(2.0, -4.6),
	]},
	"flower_opening": {"label": Vector2(5.5, 14.3), "outline": [
		Vector2(4.3, 10.5), Vector2(7.7, 9.8), Vector2(9.7, 9.6), Vector2(11.5, 11.4),
		Vector2(11.8, 13.2), Vector2(13.0, 15.6), Vector2(10.9, 16.5), Vector2(8.0, 16.3),
		Vector2(5.8, 15.1), Vector2(4.7, 13.2),
	]},
	"fern_marsh": {"label": Vector2(19.5, 10.5), "outline": [
		Vector2(12.1, 11.1), Vector2(13.9, 9.1), Vector2(16.1, 8.2), Vector2(18.0, 8.8),
		Vector2(19.7, 8.4), Vector2(21.2, 10.0), Vector2(21.8, 12.3), Vector2(20.7, 14.9),
		Vector2(18.6, 16.7), Vector2(16.2, 16.3), Vector2(13.4, 15.4), Vector2(12.3, 13.2),
	]},
	"lanternfold": {"label": Vector2(44.0, 7.5), "outline": [
		Vector2(33.4, 3.2), Vector2(35.5, -0.4), Vector2(39.5, -0.7), Vector2(44.0, -0.5),
		Vector2(49.0, -0.7), Vector2(53.5, -0.4), Vector2(55.3, 2.6), Vector2(55.4, 7.0),
		Vector2(55.0, 11.5), Vector2(53.0, 15.4), Vector2(47.0, 15.8), Vector2(41.0, 15.6),
		Vector2(35.5, 15.7), Vector2(33.2, 12.0), Vector2(33.0, 7.5),
	]},
	"dewmeadow": {"label": Vector2(7.0, 22.5), "outline": [
		Vector2(-3.6, 21.5), Vector2(-2.0, 19.6), Vector2(2.0, 18.9), Vector2(7.0, 19.1),
		Vector2(12.5, 19.0), Vector2(16.8, 19.6), Vector2(17.6, 22.0), Vector2(17.2, 26.0),
		Vector2(14.0, 27.7), Vector2(8.0, 27.9), Vector2(2.0, 27.6), Vector2(-2.5, 26.5),
		Vector2(-3.7, 24.0),
	]},
	"pond": {"label": Vector2(25.0, 2.0)},
}

var world: GladeWorld
var camera: Camera2D
var sightings: Dictionary = {}
var _pointer_down := false

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(230, 144)
	process_mode = Node.PROCESS_MODE_PAUSABLE

func _process(_delta: float) -> void:
	queue_redraw()

func _draw() -> void:
	var frame := Rect2(Vector2.ZERO, size)
	draw_rect(frame, Color("#18241f"))
	draw_rect(frame, Color("#b7a16e"), false, 2.0)
	var inner := _inner_rect()
	draw_rect(inner, Color("#384b3d"))
	if world == null or camera == null:
		return
	var bounds := TERRAIN.WORLD_BOUNDS
	for region: Dictionary in TERRAIN.REGIONS:
		var outline := _region_polygon(region.id, inner)
		if outline.is_empty():
			continue
		var color: Color = region.color
		color.a = 0.68
		draw_colored_polygon(outline, color)
		outline.append(outline[0])
		draw_polyline(outline, Color("#d0c6a5", 0.6), 1.0, true)
	for region: Dictionary in TERRAIN.REGIONS:
		if REGION_LAYOUT.has(region.id):
			_draw_region_label(region, inner)
	var routes: Array = TERRAIN.all_routes()
	for route: Array in routes:
		for index in range(1, route.size()):
			var from_cell: Vector2i = route[index - 1]
			var to_cell: Vector2i = route[index]
			var from := Vector2(from_cell * TERRAIN.TILE_SIZE) + Vector2.ONE * 16.0
			var to := Vector2(to_cell * TERRAIN.TILE_SIZE) + Vector2.ONE * 16.0
			draw_line(_map_point(from, bounds, inner), _map_point(to, bounds, inner), Color("#e3cc91"), 1.5)
	var view_size := get_viewport_rect().size / camera.zoom
	var camera_rect := Rect2(camera.position - view_size * 0.5, view_size)
	draw_rect(_map_rect(camera_rect, bounds, inner), Color("#f6e9c2"), false, 1.0)
	for landmark: String in GladeWorld.LANDMARKS:
		var point: Vector2 = GladeWorld.LANDMARKS[landmark]
		draw_circle(_map_point(point, bounds, inner), 2.0, Color("#e9ddba"))
	draw_circle(_map_point(TERRAIN.MUSHROOM_HOLLOW_LANDMARK, bounds, inner), 2.5, Color("#e9ddba"))
	draw_circle(_map_point(TERRAIN.BERRY_THICKET_LANDMARK, bounds, inner), 2.5, Color("#e9ddba"))
	draw_circle(_map_point(TERRAIN.ROCKY_RIDGE_LANDMARK, bounds, inner), 2.5, Color("#e9ddba"))
	draw_circle(_map_point(TERRAIN.MOONLIT_CLEARING_LANDMARK, bounds, inner), 2.5, Color("#e9ddba"))
	for index in world.cast.size():
		var resident := world.cast[index]
		draw_circle(_map_point(resident.spot, bounds, inner), 3.1, RESIDENT_COLORS[index % RESIDENT_COLORS.size()])
		draw_arc(_map_point(resident.spot, bounds, inner), 3.1, 0.0, TAU, 12, Color("#17231e"), 0.75)
	for value: Variant in sightings.values():
		if not value is Dictionary:
			continue
		var marker := _sighting_marker_position(value, inner)
		if marker.x < 0.0:
			continue
		var diamond := PackedVector2Array([
			marker + Vector2(0.0, -4.5), marker + Vector2(4.5, 0.0),
			marker + Vector2(0.0, 4.5), marker + Vector2(-4.5, 0.0),
		])
		draw_colored_polygon(diamond, Color("#f0c86a"))
		diamond.append(diamond[0])
		draw_polyline(diamond, Color("#18241f"), 1.0, true)

func _sighting_marker_position(sighting: Dictionary, inner: Rect2) -> Vector2:
	var raw_x: Variant = sighting.get("x", null)
	var raw_y: Variant = sighting.get("y", null)
	if not (raw_x is int or raw_x is float) or not (raw_y is int or raw_y is float):
		return Vector2(-1.0, -1.0)
	var point := Vector2(float(raw_x), float(raw_y))
	var bounds := TERRAIN.WORLD_BOUNDS
	if point.x < bounds.position.x or point.x > bounds.end.x \
		or point.y < bounds.position.y or point.y > bounds.end.y:
		return Vector2(-1.0, -1.0)
	return _map_point(point, bounds, inner)

func _region_polygon(region_id: String, inner: Rect2) -> PackedVector2Array:
	var points := PackedVector2Array()
	if region_id == "pond":
		for point: Vector2 in TERRAIN.POND.outline():
			points.append(_map_point(point, TERRAIN.WORLD_BOUNDS, inner))
	elif REGION_LAYOUT.has(region_id):
		for tile: Vector2 in REGION_LAYOUT[region_id].outline:
			points.append(_map_point(tile * TERRAIN.TILE_SIZE, TERRAIN.WORLD_BOUNDS, inner))
	return points

func _region_label_rect(region: Dictionary, inner: Rect2) -> Rect2:
	var font := get_theme_default_font()
	var font_size := int(REGION_LAYOUT[region.id].get("font_size", REGION_FONT_SIZE))
	var lines: PackedStringArray = region.name.split(" ", false)
	var text_width := 0.0
	for line: String in lines:
		text_width = maxf(text_width, font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x)
	var text_height: float = font.get_height(font_size) * lines.size()
	var tile: Vector2 = REGION_LAYOUT[region.id].label
	var center := _map_point(tile * TERRAIN.TILE_SIZE, TERRAIN.WORLD_BOUNDS, inner)
	return Rect2((center - Vector2(text_width, text_height) * 0.5).round(), Vector2(text_width, text_height).round())

func _draw_region_label(region: Dictionary, inner: Rect2) -> void:
	var font := get_theme_default_font()
	var font_size := int(REGION_LAYOUT[region.id].get("font_size", REGION_FONT_SIZE))
	var caption := _region_label_rect(region, inner)
	var lines: PackedStringArray = region.name.split(" ", false)
	for index in lines.size():
		var line: String = lines[index]
		var line_width := font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		var baseline := caption.position + Vector2((caption.size.x - line_width) * 0.5,
			font.get_ascent(font_size) + font.get_height(font_size) * index)
		draw_string_outline(font, baseline, line, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 2, Color("#18241f"))
		draw_string(font, baseline, line, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color("#f3ecd6"))

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_pointer_down = _inner_rect().has_point(event.position)
			if _pointer_down:
				_request_map_position(event.position)
				accept_event()
		else:
			_pointer_down = false
	elif event is InputEventMouseMotion and _pointer_down:
		var motion := event as InputEventMouseMotion
		if motion.button_mask & MOUSE_BUTTON_MASK_LEFT:
			_request_map_position(motion.position)
			accept_event()

func _inner_rect() -> Rect2:
	return Rect2(Vector2(MARGIN, MARGIN), size - Vector2(MARGIN * 2.0, MARGIN * 2.0))

func _request_map_position(pointer: Vector2) -> void:
	var inner := _inner_rect()
	var normalized: Vector2 = (pointer - inner.position) / inner.size
	map_requested.emit(TERRAIN.WORLD_BOUNDS.position + normalized * TERRAIN.WORLD_BOUNDS.size)

func _map_point(point: Vector2, bounds: Rect2, rect: Rect2) -> Vector2:
	return rect.position + (point - bounds.position) / bounds.size * rect.size

func _map_rect(area: Rect2, bounds: Rect2, rect: Rect2) -> Rect2:
	return Rect2(_map_point(area.position, bounds, rect), area.size / bounds.size * rect.size)
