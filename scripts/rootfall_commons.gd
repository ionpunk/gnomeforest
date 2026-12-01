class_name RootfallCommons
extends Node2D

# The root-fall commons props (Kevin 2026-11-30): a flagstone terrace in front of the root-fall,
# between it and the meeting stump, with two log benches, a bark-roofed rain shelter at its east end
# and three jar-lanterns set on the ground (Kevin: no posts), lit after dusk. Every prop has its own generated sprite (UniqueArt, never
# the same one twice; right-click to switch). A prop whose pool is still empty is simply not drawn.
# Nothing here blocks walking: residents can sit on the benches and stand under the shelter.

const TILE := 32
const POOL_DIR := "res://art/props/commons/"
# The terrace's tile rect; benches, shelter and lanterns are anchored by their bottom centre in
# world pixels. Frontmost first in PROPS so right-click picks what is drawn on top.
const TERRACE_RECT := Rect2i(3, 1, 5, 2)
const PROPS := [
	{"key": "commons:lantern:west", "kind": "lantern", "foot": Vector2(132, 70), "label": "Jar-lantern"},
	{"key": "commons:lantern:east", "kind": "lantern", "foot": Vector2(250, 74), "label": "Jar-lantern"},
	{"key": "commons:lantern:south", "kind": "lantern", "foot": Vector2(196, 104), "label": "Jar-lantern"},
	{"key": "commons:bench:north", "kind": "bench", "foot": Vector2(172, 60), "label": "Commons bench"},
	{"key": "commons:bench:south", "kind": "bench", "foot": Vector2(206, 92), "label": "Commons bench"},
	{"key": "commons:shelter", "kind": "shelter", "foot": Vector2(296, 66), "label": "Rain shelter"},
	{"key": "commons:terrace", "kind": "terrace", "foot": Vector2(), "label": "Commons terrace"},
]
# Ground kept dry under the rain shelter's roof (2026-12-01): the 64 px sprite's footprint and the
# strip just in front of it, in world pixels. Used by the world for damp; see RAIN-SHELTER-OPTIONS.md.
static func shelter_dry_area() -> Rect2:
	for prop: Dictionary in PROPS:
		if prop.kind == "shelter":
			return Rect2(Vector2(prop.foot) + Vector2(-32, -40), Vector2(64, 48))
	return Rect2()

const LANTERN_COLOR := Color("#ffc46b")
const LANTERN_ENERGY := 0.85

var sprites := {}  # key -> Sprite2D
var lights: Array[PointLight2D] = []
var _terrain: Node
var _lit := 0.0

static func pool_of(kind: String) -> String:
	return POOL_DIR + kind + "/"

static func terrace_area() -> Rect2:
	return Rect2(Vector2(TERRACE_RECT.position * TILE), Vector2(TERRACE_RECT.size * TILE))

func setup(terrain: Node) -> void:
	name = "RootfallCommonsProps"
	_terrain = terrain
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	# Drawn back to front: terrace on the ground, then the props by their foot line.
	var order: Array = PROPS.duplicate()
	order.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var a_key := -1.0e9 if a.kind == "terrace" else float(a.foot.y)
		var b_key := -1.0e9 if b.kind == "terrace" else float(b.foot.y)
		return a_key < b_key)
	for prop: Dictionary in order:
		var sprite := Sprite2D.new()
		sprite.name = str(prop.key).replace(":", "_")
		sprite.centered = false
		sprite.z_index = 0 if prop.kind == "terrace" else 1
		add_child(sprite)
		sprites[prop.key] = sprite
		if prop.kind == "lantern":
			var light := PointLight2D.new()
			light.name = "Glow"
			light.color = LANTERN_COLOR
			light.energy = 0.0
			light.texture = _glow_texture()
			light.texture_scale = 2.2
			light.visible = false
			sprite.add_child(light)
			lights.append(light)
	refresh()

# Loaves left at the commons (2026-12-01): up to three loaf sprites (the 16 x 16 item art, 1:1) on
# the terrace in front of the south bench. Nothing shows while the loaf has no art.
const BREAD_SPOTS := [Vector2(-12, 6), Vector2(0, 8), Vector2(12, 6)]
var loaves: Array[Sprite2D] = []

var _bread_shown := -1

func set_bread(count: int) -> void:
	if count == _bread_shown:
		return
	_bread_shown = count
	var texture := UniqueArt.item_texture("loaf") if count > 0 else null
	var foot := Vector2.ZERO
	for prop: Dictionary in PROPS:
		if prop.key == "commons:bench:south":
			foot = prop.foot
	for index in BREAD_SPOTS.size():
		if index >= loaves.size():
			var sprite := Sprite2D.new()
			sprite.name = "Loaf%d" % index
			sprite.z_index = 1
			add_child(sprite)
			loaves.append(sprite)
		var loaf := loaves[index]
		loaf.texture = texture
		loaf.visible = texture != null and index < count
		loaf.position = foot + BREAD_SPOTS[index]

func placements() -> Array:
	var keys: Array = []
	for prop: Dictionary in PROPS:
		keys.append([prop.key, pool_of(prop.kind)])
	return keys

func refresh() -> void:
	var assigned := UniqueArt.assign(placements())
	for prop: Dictionary in PROPS:
		var sprite: Sprite2D = sprites[prop.key]
		var texture: Texture2D = null
		if assigned.has(prop.key):
			texture = GladeVillage.load_texture_file(UniqueArt.path_of(pool_of(prop.kind), assigned[prop.key]))
		sprite.texture = texture
		sprite.visible = texture != null
		var cast_key := "commons:" + str(prop.key)
		if _terrain != null and _terrain.has_method("_unregister_daylight_cast"):
			_terrain._unregister_daylight_cast(cast_key)
		if texture == null:
			continue
		var size := texture.get_size()
		if prop.kind == "terrace":
			var area := terrace_area()
			sprite.position = (area.get_center() - size * 0.5).round()
			continue
		sprite.position = (prop.foot - Vector2(size.x * 0.5, size.y)).round()
		for light in sprite.get_children():
			if light is PointLight2D:
				light.position = Vector2(size.x * 0.5, size.y * 0.55)
		if _terrain != null and _terrain.has_method("_register_daylight_cast"):
			_terrain._register_daylight_cast(texture, Rect2(Vector2.ZERO, size), sprite.position + Vector2(size.x * 0.5, size.y),
				Vector2(-size.x * 0.5, -size.y), cast_key)

# 0 in daylight, 1 at night: the jar-lanterns glow once the sun is mostly down.
func set_darkness(darkness: float) -> void:
	_lit = clampf((darkness - 0.35) / 0.4, 0.0, 1.0)
	for light in lights:
		var sprite := light.get_parent() as Sprite2D
		light.visible = _lit > 0.0 and sprite.visible
		light.energy = LANTERN_ENERGY * _lit

func lanterns_lit() -> bool:
	return _lit > 0.0

func target_at(world_point: Vector2) -> Dictionary:
	for prop: Dictionary in PROPS:
		var sprite: Sprite2D = sprites.get(prop.key)
		if sprite == null or not sprite.visible:
			continue
		if sprite.is_pixel_opaque(sprite.to_local(world_point)):
			return {"key": prop.key, "pool": pool_of(prop.kind), "label": prop.label, "asset_id": prop.key,
				"on_change": refresh}
	return {}

static func _glow_texture() -> Texture2D:
	var gradient := Gradient.new()
	gradient.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	texture.width = 64
	texture.height = 64
	return texture
