class_name GladeVillage
extends Node2D

# Lanternfold and the meadow habitats. Everything comes from art/village/manifest.json
# (written by tools/build_village_manifest.py). A prop with no art/village/<id>.png yet
# is drawn as a coloured footprint placeholder. Dropping the PNG in replaces it.

const MANIFEST_PATH := "res://art/village/manifest.json"
const SPRITE_DIR := "res://art/village/"
const TILE := 32
const CANDIDATE_DIR := "res://art/village/candidates/"
const CANDIDATE_INDEX_PATH := "res://art/village/candidates/index.json"
const DEFAULT_CHOICES_PATH := "user://village_art_choices.json"

static var _data: Dictionary = {}
static var _candidate_index: Dictionary = {}
static var _choices: Dictionary = {}
static var _choices_loaded := false
static var choices_path := DEFAULT_CHOICES_PATH
static var candidate_dir := CANDIDATE_DIR

class VillageProp extends Node2D:
	var sprite_id := ""
	var prop_name := ""
	var sprite_size := Vector2.ZERO
	var footprint_size := Vector2.ZERO
	var color := Color.WHITE
	var solid := true
	var texture: Texture2D
	# True once the prop stands in the world's y-sorted branch with the residents.
	var foreground := false
	# Jar-lantern posts carry a light that glows on nights a villager lit them.
	var glow: PointLight2D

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
var chooser: PopupMenu
var _world: Node2D
static var _opaque_cache: Dictionary = {}
var chooser_sprite_id := ""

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

# art/village/candidates/index.json: {sprite_id: {"pick": "03", "candidates": ["01", "02", ...]}}
# written by the art session. Each candidate is candidates/<sprite_id>/<NN>.png.
static func candidate_index() -> Dictionary:
	if _candidate_index.is_empty():
		var file := FileAccess.open(CANDIDATE_INDEX_PATH, FileAccess.READ)
		if file != null:
			var parsed: Variant = JSON.parse_string(file.get_as_text())
			if parsed is Dictionary:
				_candidate_index = parsed
	return _candidate_index

static func candidate_ids(sprite_id: String) -> Array:
	var entry: Variant = candidate_index().get(sprite_id, {})
	if entry is Dictionary:
		return (entry as Dictionary).get("candidates", [])
	return []

static func candidate_path(sprite_id: String, candidate: String) -> String:
	return "%s%s/%s.png" % [candidate_dir, sprite_id, candidate]

static func _load_choices() -> void:
	if _choices_loaded:
		return
	_choices_loaded = true
	_choices = {}
	if FileAccess.file_exists(choices_path):
		var file := FileAccess.open(choices_path, FileAccess.READ)
		var parsed: Variant = JSON.parse_string(file.get_as_text()) if file != null else null
		if parsed is Dictionary:
			_choices = parsed

# The player's chosen candidate for a sprite ("" means the art session's pick).
static func chosen_candidate(sprite_id: String) -> String:
	_load_choices()
	var choice := str(_choices.get(sprite_id, ""))
	return choice if choice in candidate_ids(sprite_id) else ""

static func set_chosen_candidate(sprite_id: String, candidate: String) -> void:
	_load_choices()
	if candidate.is_empty():
		_choices.erase(sprite_id)
	else:
		_choices[sprite_id] = candidate
	var file := FileAccess.open(choices_path, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(_choices, "	"))

static func reset_choice_state(path: String) -> void:
	choices_path = path
	_choices = {}
	_choices_loaded = false

# Chosen candidate, else the art session's pick, else null (placeholder).
static func texture_for(sprite_id: String) -> Texture2D:
	var choice := chosen_candidate(sprite_id)
	if not choice.is_empty():
		var chosen := load_texture_file(candidate_path(sprite_id, choice))
		if chosen != null:
			return chosen
	return load_texture_file(texture_path(sprite_id))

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
		prop.texture = texture_for(prop.sprite_id)
		var origin := cell_of(placement.cell)
		prop.position = Vector2(origin * TILE) + Vector2(prop.footprint_size.x * 0.5, prop.footprint_size.y)
		add_child(prop)
		props.append(prop)
		if is_lane_lantern(prop.sprite_id):
			prop.glow = PointLight2D.new()
			prop.glow.name = "Glow"
			prop.glow.color = RootfallCommons.LANTERN_COLOR
			prop.glow.energy = 0.0
			prop.glow.texture = RootfallCommons._glow_texture()
			prop.glow.texture_scale = 2.4
			prop.glow.position = Vector2(0, -prop.sprite_size.y * 0.75)
			prop.glow.visible = false
			prop.add_child(prop.glow)

# ---- Right-click candidate chooser ----

# Frontmost textured prop under a world point that has more than one candidate.
func prop_at(world_point: Vector2) -> VillageProp:
	var best: VillageProp = null
	for prop in props:
		if prop.texture == null or candidate_ids(prop.sprite_id).size() < 2:
			continue
		var local := world_point - prop.global_position
		var size := Vector2(prop.texture.get_size())
		if Rect2(Vector2(-size.x * 0.5, -size.y), size).has_point(local):
			if best == null or prop.global_position.y > best.global_position.y:
				best = prop
	return best

# ---- Lane jar-lanterns (2026-12-01) ----
# The jar-lantern posts along the homestead lanes stay dark unless a villager carrying a hand lantern
# lights them after dusk (World "light_lane_lantern"); the world passes which ones are lit tonight.

static func is_lane_lantern(sprite_id: String) -> bool:
	return sprite_id.begins_with("jar_lantern_post")

# Placement name -> foot point (bottom centre of the footprint) of every lane jar-lantern post.
static func lane_lantern_feet() -> Dictionary:
	var out := {}
	var sprites: Dictionary = data().get("sprites", {})
	for placement: Dictionary in data().get("placements", []):
		if not is_lane_lantern(str(placement.sprite)):
			continue
		var entry: Dictionary = sprites[placement.sprite]
		var footprint := Vector2(int(entry.footprint[0]), int(entry.footprint[1])) * TILE
		out[str(placement.name)] = Vector2(cell_of(placement.cell) * TILE) + Vector2(footprint.x * 0.5, footprint.y)
	return out

func set_lane_lanterns(lit: Dictionary, darkness: float) -> void:
	var glow := clampf((darkness - 0.35) / 0.4, 0.0, 1.0)
	for prop in props:
		if prop.glow == null:
			continue
		var on := bool(lit.get(prop.prop_name, false)) and glow > 0.0
		prop.glow.visible = on
		prop.glow.energy = RootfallCommons.LANTERN_ENERGY * glow if on else 0.0

func refresh_sprite(sprite_id: String) -> void:
	var texture := texture_for(sprite_id)
	for prop in props:
		if prop.sprite_id == sprite_id:
			prop.texture = texture
			prop.queue_redraw()
			_place_depth(prop)

# ---- Foreground depth ----
# Real art for a solid prop stands up from the ground: it joins the world's y-sorted branch, anchored
# on its foot line, so a resident behind it is drawn behind it, and it fades while it hides one
# (like the foreground trees in GladePropFeedback). Placeholders, overlays and walkable props
# (bridge, dock, burrows, the story ring) stay flat on the ground under everyone.

func set_up_foreground(world: Node2D) -> void:
	_world = world
	for prop in props:
		_place_depth(prop)

func _place_depth(prop: VillageProp) -> void:
	if _world == null:
		return
	var stands := prop.texture != null and prop.solid
	if stands == prop.foreground:
		return
	prop.reparent(_world if stands else self)
	prop.foreground = stands
	prop.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	prop.modulate.a = 1.0

func _process(delta: float) -> void:
	if _world == null:
		return
	var actors: Variant = _world.get("cast")
	if not actors is Array:
		return
	for prop in props:
		if not prop.foreground:
			continue
		var target := GladePropFeedback.COVERED_ALPHA if covers_resident(prop, actors) else 1.0
		var alpha := lerpf(prop.modulate.a, target, 1.0 - exp(-delta / 0.075))
		prop.modulate.a = target if absf(alpha - target) < 0.01 else alpha

# True when a visible resident stands behind the prop (feet above its foot line) and part of their
# body falls on an opaque pixel of its art.
static func covers_resident(prop: VillageProp, residents: Array) -> bool:
	if prop.texture == null:
		return false
	var size := Vector2(prop.texture.get_size())
	var box := Rect2(prop.global_position + Vector2(-size.x * 0.5, -size.y), size).grow(12.0)
	for actor_value in residents:
		var actor := actor_value as GladeResident
		if actor == null or not actor.is_visible_in_tree():
			continue
		if actor.global_position.y >= prop.global_position.y or not box.has_point(actor.global_position):
			continue
		for sample: Vector2 in GladePropFeedback.RESIDENT_BODY_SAMPLES:
			if opaque_at(prop, actor.to_global(actor.offset + sample)):
				return true
	return false

static func opaque_at(prop: VillageProp, world_point: Vector2) -> bool:
	if prop.texture == null:
		return false
	var key := prop.texture.get_instance_id()
	if not _opaque_cache.has(key):
		var source := prop.texture.get_image()
		if source != null and source.is_compressed():
			source.decompress()
		_opaque_cache[key] = source
	var image: Image = _opaque_cache[key]
	if image == null:
		return false
	var local := world_point - prop.global_position + Vector2(image.get_width() * 0.5, image.get_height())
	var pixel := Vector2i(floori(local.x), floori(local.y))
	if pixel.x < 0 or pixel.y < 0 or pixel.x >= image.get_width() or pixel.y >= image.get_height():
		return false
	return image.get_pixelv(pixel).a > 0.5

# Opens the chooser menu for the prop under the point. Returns true when a menu opened.
func open_chooser(world_point: Vector2, screen_point: Vector2i) -> bool:
	var prop := prop_at(world_point)
	if prop == null:
		return false
	chooser_sprite_id = prop.sprite_id
	if chooser == null:
		chooser = PopupMenu.new()
		chooser.name = "SpriteChooser"
		chooser.id_pressed.connect(_on_chooser_id_pressed)
		add_child(chooser)
	chooser.clear()
	var index: Dictionary = candidate_index().get(chooser_sprite_id, {})
	var pick := str(index.get("pick", ""))
	var current := chosen_candidate(chooser_sprite_id)
	chooser.add_item("%s: choose a look" % chooser_sprite_id.replace("_", " "), -1)
	chooser.set_item_disabled(0, true)
	var ids := candidate_ids(chooser_sprite_id)
	for position in ids.size():
		var candidate := str(ids[position])
		var label := "Look %s%s" % [candidate, " (default)" if candidate == pick else ""]
		chooser.add_icon_radio_check_item(_thumbnail(chooser_sprite_id, candidate), label, position)
		chooser.set_item_checked(chooser.item_count - 1,
			candidate == current or (current.is_empty() and candidate == pick))
	ReworkArtLedger.append_menu_items(chooser, chooser_sprite_id)
	chooser.popup(Rect2i(screen_point, Vector2i.ZERO))
	return true

# Frontmost prop under a world point, with or without candidates or art (placeholders included).
func any_prop_at(world_point: Vector2) -> VillageProp:
	var best: VillageProp = null
	for prop in props:
		var size := prop.sprite_size if prop.texture == null else Vector2(prop.texture.get_size())
		var local := world_point - prop.global_position
		if Rect2(Vector2(-size.x * 0.5, -size.y), size).has_point(local):
			if best == null or prop.global_position.y > best.global_position.y:
				best = prop
	return best

# The menu for a prop with no alternate art: its name and the "Rework art" entry only.
func open_rework_menu(world_point: Vector2, screen_point: Vector2i) -> bool:
	var prop := any_prop_at(world_point)
	if prop == null:
		return false
	chooser_sprite_id = prop.sprite_id
	if chooser == null:
		chooser = PopupMenu.new()
		chooser.name = "SpriteChooser"
		chooser.id_pressed.connect(_on_chooser_id_pressed)
		add_child(chooser)
	chooser.clear()
	chooser.add_item("%s: no other looks yet" % chooser_sprite_id.replace("_", " "), -1)
	chooser.set_item_disabled(0, true)
	ReworkArtLedger.append_menu_items(chooser, chooser_sprite_id)
	chooser.popup(Rect2i(screen_point, Vector2i.ZERO))
	return true

func _thumbnail(sprite_id: String, candidate: String) -> Texture2D:
	var texture := load_texture_file(candidate_path(sprite_id, candidate))
	if texture == null:
		return null
	var image := texture.get_image()
	if image.get_width() > 64 or image.get_height() > 64:
		# Menu thumbnails only; the sprite itself is never resized.
		var factor := 64.0 / maxf(image.get_width(), image.get_height())
		image.resize(maxi(1, int(image.get_width() * factor)), maxi(1, int(image.get_height() * factor)),
			Image.INTERPOLATE_NEAREST)
	return ImageTexture.create_from_image(image)

func _on_chooser_id_pressed(id: int) -> void:
	if ReworkArtLedger.handle_menu_id(id, chooser_sprite_id, "village", chooser_sprite_id.replace("_", " ")):
		return
	var ids := candidate_ids(chooser_sprite_id)
	if id < 0 or id >= ids.size():
		return
	choose_candidate(chooser_sprite_id, str(ids[id]))

func choose_candidate(sprite_id: String, candidate: String) -> void:
	var index: Dictionary = candidate_index().get(sprite_id, {})
	set_chosen_candidate(sprite_id, "" if candidate == str(index.get("pick", "")) else candidate)
	refresh_sprite(sprite_id)
