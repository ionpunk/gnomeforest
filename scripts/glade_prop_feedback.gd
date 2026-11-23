class_name GladePropFeedback
extends Node2D

signal interaction_feedback_requested(prop_kind: StringName, source: StringName, world_position: Vector2)

const TILE_SIZE := 32
const FOREST_ATLAS := preload("res://art/forest_props.png")
const MUSHROOM_COLUMNS := [0, 1, 6]
const CLICK_RADIUS := 30.0
const CONTACT_RADIUS := 19.0
const CONTACT_RELEASE_RADIUS := 28.0
const EFFECT_COOLDOWN := 0.35
const FOREGROUND_OAK := "tree:0:8"
const COVERED_ALPHA := 0.45
const RESIDENT_BODY_SAMPLES := [Vector2.ZERO, Vector2(0, -7), Vector2(0, 6),
	Vector2(-6, 0), Vector2(6, 0)]

var props: Array[Dictionary] = []
var _pressed_prop_key := ""
var _resident_contacts: Dictionary = {}
var _foreground_hut: Sprite2D
var _foreground_oak: Sprite2D

func initialize(floor_layer: TileMapLayer, old_growth: TileMapLayer) -> void:
	_extract_mushrooms(floor_layer)
	_extract_trees(old_growth)

func set_up_foreground(world: Node2D, hut: Sprite2D) -> void:
	_foreground_hut = hut
	world.add_child(hut)
	var oak_index := _prop_index_for_key(FOREGROUND_OAK)
	if oak_index < 0:
		return
	var pivot: Node2D = props[oak_index].pivot
	pivot.reparent(world)
	# A four-pixel overhang reaches the walkable edge south of the glade.
	pivot.position += Vector2(4, 4)
	_foreground_oak = props[oak_index].sprite

func _process(delta: float) -> void:
	var terrain := get_parent() as Node2D
	var world: Node = terrain.get_parent() if terrain != null else null
	if world == null:
		return
	var actors: Variant = world.get("cast")
	if actors is Array:
		step_contacts(actors as Array)
		if _foreground_hut != null:
			_fade_foreground(_foreground_hut, _foreground_hut.global_position.y, actors, delta)
		if _foreground_oak != null:
			var pivot := _foreground_oak.get_parent() as Node2D
			_fade_foreground(_foreground_oak, pivot.global_position.y, actors, delta)
	for prop in props:
		prop.cooldown = maxf(0.0, float(prop.cooldown) - delta)

func _fade_foreground(sprite: Sprite2D, foot_y: float, residents: Array, delta: float) -> void:
	var target := COVERED_ALPHA if _covers_resident(sprite, foot_y, residents) else 1.0
	var alpha := lerpf(sprite.modulate.a, target, 1.0 - exp(-delta / 0.075))
	sprite.modulate.a = target if absf(alpha - target) < 0.01 else alpha

func _covers_resident(sprite: Sprite2D, foot_y: float, residents: Array) -> bool:
	for actor: GladeResident in residents:
		if not actor.is_visible_in_tree() or actor.global_position.y >= foot_y:
			continue
		for sample: Vector2 in RESIDENT_BODY_SAMPLES:
			var body_pixel := actor.to_global(actor.offset + sample)
			if sprite.is_pixel_opaque(sprite.to_local(body_pixel)):
				return true
	return false

func handle_pointer(event: InputEvent) -> bool:
	return handle_pointer_at(event, get_global_mouse_position())

func handle_pointer_at(event: InputEvent, world_position: Vector2) -> bool:
	if not event is InputEventMouseButton:
		return false
	var button := event as InputEventMouseButton
	if button.button_index != MOUSE_BUTTON_LEFT:
		return false
	if button.pressed:
		var index := _nearest_prop_index(world_position, CLICK_RADIUS)
		_pressed_prop_key = str(props[index].key) if index >= 0 else ""
		return false
	var pressed_key := _pressed_prop_key
	_pressed_prop_key = ""
	if pressed_key.is_empty():
		return false
	var index := _nearest_prop_index(world_position, CLICK_RADIUS)
	if index < 0 or str(props[index].key) != pressed_key:
		return false
	return interact_at(world_position, &"visitor")

func interact_at(world_position: Vector2, source: StringName) -> bool:
	var index := _nearest_prop_index(world_position, CLICK_RADIUS)
	if index < 0:
		return false
	_activate(index, source)
	return true

func step_contacts(residents: Array) -> void:
	var current_contacts: Dictionary = {}
	for resident_value in residents:
		var resident := resident_value as GladeResident
		if resident == null:
			continue
		var prior_key := str(_resident_contacts.get(resident.id, ""))
		var release_index := _prop_index_for_key(prior_key)
		if release_index >= 0 and resident.spot.distance_to(_prop_position(props[release_index])) <= CONTACT_RELEASE_RADIUS:
			current_contacts[resident.id] = prior_key
			continue
		var index := _nearest_prop_index(resident.spot, CONTACT_RADIUS)
		if index < 0:
			continue
		var key := str(props[index].key)
		current_contacts[resident.id] = key
		if key != prior_key:
			_activate(index, &"resident")
	_resident_contacts = current_contacts

func _extract_mushrooms(layer: TileMapLayer) -> void:
	var cells := layer.get_used_cells()
	for cell in cells:
		if layer.get_cell_source_id(cell) != 1:
			continue
		var atlas_cell := layer.get_cell_atlas_coords(cell)
		if atlas_cell.y != 6 or not MUSHROOM_COLUMNS.has(atlas_cell.x):
			continue
		layer.erase_cell(cell)
		var key := "mushroom:%d:%d" % [cell.x, cell.y]
		var position := Vector2(cell * TILE_SIZE) + Vector2(16.0, 16.0)
		_add_prop(&"mushroom", key, FOREST_ATLAS, Rect2(atlas_cell * TILE_SIZE, Vector2i.ONE * TILE_SIZE), position)

func _extract_trees(layer: TileMapLayer) -> void:
	var cells := layer.get_used_cells()
	for cell in cells:
		var source_id := layer.get_cell_source_id(cell)
		var atlas_cell := layer.get_cell_atlas_coords(cell)
		var is_local_tree := source_id == 1 and atlas_cell.y in [0, 3] and atlas_cell.x in [0, 3, 6, 9, 12]
		var is_terrain_tree := source_id == 0 and atlas_cell.y == 8 and atlas_cell.x in [0, 3]
		if not is_local_tree and not is_terrain_tree:
			continue
		var source := layer.tile_set.get_source(source_id) as TileSetAtlasSource
		if source == null or source.texture == null:
			continue
		for y in range(3):
			for x in range(3):
				layer.erase_cell(cell + Vector2i(x, y))
		var key := "tree:%d:%d" % [cell.x, cell.y]
		var position := Vector2(cell * TILE_SIZE) + Vector2(48.0, 80.0)
		var navigation_footprint := Rect2(Vector2(cell * TILE_SIZE),
			Vector2.ONE * (TILE_SIZE * 3))
		_add_prop(&"tree", key, source.texture,
			Rect2(atlas_cell * TILE_SIZE, Vector2i.ONE * (TILE_SIZE * 3)),
			position, navigation_footprint)

func _add_prop(kind: StringName, key: String, atlas: Texture2D, region: Rect2,
		position: Vector2, navigation_footprint: Rect2 = Rect2()) -> void:
	var pivot := Node2D.new()
	pivot.name = key.replace(":", "_")
	pivot.position = position
	add_child(pivot)
	var sprite := Sprite2D.new()
	sprite.name = "Sprite"
	var texture := AtlasTexture.new()
	texture.atlas = atlas
	texture.region = region
	texture.filter_clip = true
	sprite.texture = texture
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if kind == &"tree":
		sprite.position = Vector2(0, -32)
	else:
		sprite.position = Vector2(0, 0)
	pivot.add_child(sprite)
	var glow: Sprite2D
	if kind == &"mushroom":
		glow = Sprite2D.new()
		glow.name = "Glow"
		glow.texture = _make_glow_texture()
		glow.position = Vector2(0, 2)
		glow.scale = Vector2(1.05, 0.8)
		glow.modulate = Color(1.0, 0.88, 0.52, 0.0)
		glow.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		pivot.add_child(glow)
		pivot.move_child(glow, 0)
	props.append({"key": key, "kind": kind, "pivot": pivot, "sprite": sprite, "glow": glow,
		"rest_position": pivot.position, "cooldown": 0.0, "sway": 1.0,
		"navigation_footprint": navigation_footprint})

func _make_glow_texture() -> GradientTexture2D:
	var gradient := Gradient.new()
	gradient.colors = PackedColorArray([Color(1.0, 0.82, 0.42, 0.32), Color(1.0, 0.82, 0.42, 0.0)])
	gradient.offsets = PackedFloat32Array([0.0, 1.0])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.width = 32
	texture.height = 24
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	return texture

func _nearest_prop_index(position: Vector2, radius: float) -> int:
	var nearest := -1
	var nearest_distance := radius
	for index in props.size():
		var distance := _prop_position(props[index]).distance_to(position)
		if distance <= nearest_distance:
			nearest = index
			nearest_distance = distance
	return nearest

func _prop_index_for_key(key: String) -> int:
	if key.is_empty():
		return -1
	for index in props.size():
		if str(props[index].key) == key:
			return index
	return -1

func _prop_position(prop: Dictionary) -> Vector2:
	return (prop.pivot as Node2D).position

func _activate(index: int, source: StringName) -> void:
	var prop: Dictionary = props[index]
	if float(prop.cooldown) > 0.0:
		return
	prop.cooldown = EFFECT_COOLDOWN
	props[index] = prop
	var sprite := prop.sprite as Sprite2D
	var pivot := prop.pivot as Node2D
	var tween := create_tween().set_trans(Tween.TRANS_SINE)
	if prop.kind == &"mushroom":
		var glow := prop.glow as Sprite2D
		glow.modulate.a = 0.0
		sprite.position = Vector2(0, 0)
		tween.tween_property(sprite, "position", Vector2(0, -3), 0.11).set_trans(Tween.TRANS_BACK)
		tween.parallel().tween_property(glow, "modulate:a", 0.78, 0.12)
		tween.tween_property(sprite, "position", Vector2.ZERO, 0.18).set_trans(Tween.TRANS_BOUNCE)
		tween.parallel().tween_property(glow, "modulate:a", 0.0, 0.22)
	else:
		var direction := float(prop.sway)
		prop.sway = -direction
		props[index] = prop
		pivot.rotation = 0.0
		tween.tween_property(pivot, "rotation", deg_to_rad(1.6 * direction), 0.07)
		tween.tween_property(pivot, "rotation", deg_to_rad(-1.1 * direction), 0.11)
		tween.tween_property(pivot, "rotation", 0.0, 0.18)
	interaction_feedback_requested.emit(prop.kind, source, to_global(pivot.position))
