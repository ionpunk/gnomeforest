class_name GladeVillage
extends Node2D

# Lanternfold and the meadow habitats. Everything comes from art/village/manifest.json
# (written by tools/build_village_manifest.py). A prop with no art/village/<id>.png yet
# is drawn as a coloured footprint placeholder. Dropping the PNG in replaces it.

const MANIFEST_PATH := "res://art/village/manifest.json"
const SPRITE_DIR := "res://art/village/"
const TILE := 32

static var _data: Dictionary = {}

class VillageProp extends Node2D:
	var sprite_id := ""
	var prop_name := ""
	var sprite_size := Vector2.ZERO
	var footprint_size := Vector2.ZERO
	var color := Color.WHITE
	var solid := true
	var texture: Texture2D

	func _draw() -> void:
		if texture != null:
			draw_texture(texture, Vector2(-texture.get_width() * 0.5, -texture.get_height()))
			return
		var sprite_rect := Rect2(Vector2(-sprite_size.x * 0.5, -sprite_size.y), sprite_size)
		var foot_rect := Rect2(Vector2(-footprint_size.x * 0.5, -footprint_size.y), footprint_size)
		draw_rect(sprite_rect, Color(color, 0.30))
		draw_rect(foot_rect, Color(color, 0.88 if solid else 0.55))
		draw_rect(foot_rect, color.darkened(0.45), false, 1.0)
		var font := ThemeDB.fallback_font
		var label := sprite_id.replace("_", " ")
		draw_string(font, Vector2(foot_rect.position.x + 2.0, foot_rect.end.y - 3.0), label,
			HORIZONTAL_ALIGNMENT_LEFT, maxf(foot_rect.size.x - 4.0, 8.0), 7, Color(0, 0, 0, 0.9))

var props: Array[VillageProp] = []

static func data() -> Dictionary:
	if _data.is_empty():
		var file := FileAccess.open(MANIFEST_PATH, FileAccess.READ)
		if file == null:
			return {}
		var parsed: Variant = JSON.parse_string(file.get_as_text())
		if parsed is Dictionary:
			_data = parsed
	return _data

static func cell_of(raw: Variant) -> Vector2i:
	return Vector2i(int(raw[0]), int(raw[1]))

static func lane_routes() -> Array:
	var routes: Array = []
	for lane: Array in data().get("lanes", []):
		var route: Array[Vector2i] = []
		for raw: Array in lane:
			route.append(cell_of(raw))
		routes.append(route)
	return routes

static func open_areas() -> Array[Rect2i]:
	var areas: Array[Rect2i] = []
	for raw: Array in data().get("open_areas", {}).values():
		areas.append(Rect2i(int(raw[0]), int(raw[1]), int(raw[2]), int(raw[3])))
	return areas

static func is_open(tile: Vector2i) -> bool:
	for area: Rect2i in open_areas():
		if area.has_point(tile):
			return true
	return false

static func landmark_cells() -> Dictionary:
	var cells := {}
	for key: String in data().get("landmarks", {}):
		cells[key] = cell_of(data().landmarks[key])
	return cells

static func landmark_positions() -> Dictionary:
	var positions := {}
	var cells := landmark_cells()
	for key: String in cells:
		positions[key] = Vector2(cells[key] * TILE) + Vector2.ONE * (TILE * 0.5)
	return positions

# Brook cells that block walking. Cells under a walkable prop (bridge, dock) are removed.
static func water_cells() -> Dictionary:
	var water := {}
	for raw: Array in data().get("water", []):
		water[cell_of(raw)] = true
	for placement: Dictionary in data().get("placements", []):
		var entry: Dictionary = data().sprites[placement.sprite]
		if bool(entry.walkable):
			for cell: Vector2i in footprint_cells(placement):
				water.erase(cell)
	return water

static func footprint_cells(placement: Dictionary) -> Array[Vector2i]:
	var entry: Dictionary = data().sprites[placement.sprite]
	var origin := cell_of(placement.cell)
	var cells: Array[Vector2i] = []
	for dx in range(int(entry.footprint[0])):
		for dy in range(int(entry.footprint[1])):
			cells.append(origin + Vector2i(dx, dy))
	return cells

static func footprint_rect(placement: Dictionary) -> Rect2i:
	var entry: Dictionary = data().sprites[placement.sprite]
	return Rect2i(cell_of(placement.cell), Vector2i(int(entry.footprint[0]), int(entry.footprint[1])))

# A placement blocks walking only inside the open village areas. Elsewhere props overlay
# existing scenery and stay passable.
static func is_solid(placement: Dictionary) -> bool:
	var entry: Dictionary = data().sprites[placement.sprite]
	if not bool(entry.solid):
		return false
	return is_open(cell_of(placement.cell))

static func solid_rects() -> Array[Rect2i]:
	var rects: Array[Rect2i] = []
	for placement: Dictionary in data().get("placements", []):
		if is_solid(placement):
			rects.append(footprint_rect(placement))
	return rects

static func navigation_obstacles() -> Array[Rect2]:
	var obstacles: Array[Rect2] = []
	for rect: Rect2i in solid_rects():
		obstacles.append(Rect2(Vector2(rect.position * TILE), Vector2(rect.size * TILE)).grow(-2.0))
	return obstacles

# Used by terrain to keep random trees and floor flora out of the village and its props.
static func blocks_scenery(area: Rect2i) -> bool:
	for open: Rect2i in open_areas():
		if open.intersects(area):
			return true
	return false

static func texture_path(sprite_id: String) -> String:
	return SPRITE_DIR + sprite_id + ".png"

# Returns the generated art for a sprite id, or null while it is still a placeholder.
# Falls back to reading the PNG directly when Godot has not imported it yet.
static func load_texture_file(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		var imported: Variant = load(path)
		if imported is Texture2D:
			return imported
	if FileAccess.file_exists(path):
		var image := Image.load_from_file(ProjectSettings.globalize_path(path))
		if image != null and not image.is_empty():
			return ImageTexture.create_from_image(image)
	return null

func _ready() -> void:
	name = "Village"
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var sprites: Dictionary = data().get("sprites", {})
	var colors: Dictionary = data().get("group_colors", {})
	for placement: Dictionary in data().get("placements", []):
		var entry: Dictionary = sprites[placement.sprite]
		var prop := VillageProp.new()
		prop.name = "Prop_" + str(placement.name).replace("@", "_").replace(",", "_")
		prop.sprite_id = placement.sprite
		prop.prop_name = placement.name
		prop.sprite_size = Vector2(int(entry.size[0]), int(entry.size[1]))
		prop.footprint_size = Vector2(int(entry.footprint[0]), int(entry.footprint[1])) * TILE
		prop.color = Color(str(colors.get(entry.group, "#ffffff")))
		prop.solid = is_solid(placement)
		prop.texture = load_texture_file(texture_path(prop.sprite_id))
		var origin := cell_of(placement.cell)
		prop.position = Vector2(origin * TILE) + Vector2(prop.footprint_size.x * 0.5, prop.footprint_size.y)
		add_child(prop)
		props.append(prop)
