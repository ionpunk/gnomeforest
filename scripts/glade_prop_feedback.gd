class_name GladePropFeedback
extends Node2D

signal interaction_feedback_requested(prop_kind: StringName, source: StringName, world_position: Vector2)

const TILE_SIZE := 32
const MUSHROOM_COLUMNS := [0, 1, 6]
const CLICK_RADIUS := 30.0
const CONTACT_RADIUS := 19.0
const CONTACT_RELEASE_RADIUS := 28.0
const EFFECT_COOLDOWN := 0.35
const FOREGROUND_OAK := "tree:0:8"
const FOREGROUND_TREE_VISUAL_ANCHOR := Vector2(6, 0)
const SMALL_GROUND_TREE_REGION := Rect2(Vector2(96, 96), Vector2(96, 96))
const COVERED_ALPHA := 0.45
const TREE_OCCLUDER_ROW_STEP := 4
const MUSHROOM_OCCLUDER_ROW_STEP := 2
const FIREFLY_SHADOW_MASK := 2
const FIREFLY_SHADOW_GROUP := &"firefly_shadow_occluders"
const RESIDENT_BODY_SAMPLES := [Vector2.ZERO, Vector2(0, -7), Vector2(0, 6),
	Vector2(-6, 0), Vector2(6, 0)]

static var _prop_occluder_cache: Dictionary = {}

var props: Array[Dictionary] = []
var _pressed_prop_key := ""
var _resident_contacts: Dictionary = {}
var _foreground_hut: Sprite2D
var _foreground_oak: Sprite2D
var _foreground_nook: Sprite2D
var _foreground_trees: Array[Dictionary] = []
var _forest_atlas: Texture2D

func initialize(floor_layer: TileMapLayer, old_growth: TileMapLayer) -> void:
	_forest_atlas = (floor_layer.tile_set.get_source(1) as TileSetAtlasSource).texture
	_extract_mushrooms(floor_layer)
	_extract_trees(old_growth)

func set_up_foreground(world: Node2D, hut: Sprite2D) -> void:
	_foreground_hut = hut
	world.add_child(hut)
	for prop in props:
		if prop.kind != &"tree":
			continue
		var sprite := prop.sprite as Sprite2D
		var atlas_texture := sprite.texture as AtlasTexture
		if atlas_texture == null or atlas_texture.region == SMALL_GROUND_TREE_REGION:
			continue
		var pivot := prop.pivot as Node2D
		pivot.reparent(world)
		_foreground_trees.append({"sprite": sprite, "pivot": pivot})
		if str(prop.key) != FOREGROUND_OAK:
			continue
		# Keep the pilot's tested walkable overhang and align its visual shadow.
		pivot.position += Vector2(4, 4)
		_foreground_oak = sprite
		_foreground_oak.position += FOREGROUND_TREE_VISUAL_ANCHOR
		var occluder := pivot.get_node_or_null("FireflyShadowOccluder") as LightOccluder2D
		if occluder != null:
			occluder.position += FOREGROUND_TREE_VISUAL_ANCHOR
		var terrain := get_parent() as Node
		if terrain != null:
			var size := atlas_texture.region.size
			terrain.call("_register_daylight_cast", atlas_texture.atlas, atlas_texture.region,
				pivot.position - Vector2(4, 4) + FOREGROUND_TREE_VISUAL_ANCHOR,
				Vector2(-size.x * 0.5, -size.y + 12.0),
				"tree:%s" % str(prop.key))
	var terrain := get_parent() as Node2D
	var nook := terrain.get_node_or_null("SharedRootNook") as Sprite2D if terrain != null else null
	if nook != null:
		nook.reparent(world)
		var footing := nook.texture.get_height() * 0.5
		nook.position.y += footing
		nook.offset.y -= footing
		nook.z_index = 0
		_foreground_nook = nook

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
		if _foreground_nook != null:
			_fade_foreground(_foreground_nook, _foreground_nook.global_position.y, actors, delta)
		for tree in _foreground_trees:
			var pivot := tree.pivot as Node2D
			_fade_foreground(tree.sprite as Sprite2D, pivot.global_position.y, actors, delta)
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
		_add_prop(&"mushroom", key, _forest_atlas,
			Rect2(atlas_cell * TILE_SIZE, Vector2i.ONE * TILE_SIZE), position)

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
	if kind in [&"tree", &"mushroom"]:
		var row_step := TREE_OCCLUDER_ROW_STEP if kind == &"tree" else MUSHROOM_OCCLUDER_ROW_STEP
		var occluder_shape := _prop_occluder(atlas, region, sprite.position, row_step)
		if occluder_shape != null:
			var occluder := LightOccluder2D.new()
			occluder.name = "FireflyShadowOccluder"
			occluder.occluder = occluder_shape
			occluder.occluder_light_mask = FIREFLY_SHADOW_MASK
			occluder.sdf_collision = false
			occluder.add_to_group(FIREFLY_SHADOW_GROUP)
			pivot.add_child(occluder)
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

func _prop_occluder(atlas: Texture2D, region: Rect2, sprite_offset: Vector2,
		row_step: int) -> OccluderPolygon2D:
	var bounds := Rect2i(Vector2i(region.position), Vector2i(region.size))
	var cache_key := "%s:%s:%s:%s:%s:%s" % [atlas.get_instance_id(), bounds.position.x,
		bounds.position.y, bounds.size.x, bounds.size.y, row_step]
	if _prop_occluder_cache.has(cache_key):
		return _prop_occluder_cache[cache_key] as OccluderPolygon2D
	var image := atlas.get_image()
	if image == null:
		return null
	var left_edge := PackedVector2Array()
	var right_edge := PackedVector2Array()
	for y in range(bounds.position.y, bounds.end.y, row_step):
		var left := bounds.end.x
		var right := bounds.position.x - 1
		for x in range(bounds.position.x, bounds.end.x):
			if image.get_pixel(x, y).a <= 0.15:
				continue
			left = mini(left, x)
			right = maxi(right, x)
		if left > right:
			continue
		var local_y := float(y - bounds.position.y - bounds.size.y / 2) + sprite_offset.y
		left_edge.append(Vector2(float(left - bounds.position.x - bounds.size.x / 2) + sprite_offset.x,
			local_y))
		right_edge.append(Vector2(float(right - bounds.position.x - bounds.size.x / 2) + sprite_offset.x,
			local_y))
	if left_edge.size() < 2:
		return null
	var polygon := PackedVector2Array()
	polygon.append_array(left_edge)
	for index in range(right_edge.size() - 1, -1, -1):
		polygon.append(right_edge[index])
	var shape := OccluderPolygon2D.new()
	shape.polygon = polygon
	_prop_occluder_cache[cache_key] = shape
	return shape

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
