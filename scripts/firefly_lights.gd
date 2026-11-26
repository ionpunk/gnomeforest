extends Node2D

# The fireflies are a deliberate code-only pixel-art placeholder: crisp, runtime-authored
# pixel clusters and small radial lights. No generated or external image asset is used.
const MINUTES_PER_DAY := 1440
const DAWN_FADE_START := 310
const DAYLIGHT_START := 470
const DUSK_FADE_START := 1060
const NIGHT_START := 1280
const LIGHT_ENERGY := 0.16
const LIGHT_TEXTURE_SCALE := 0.42
const SHADOW_LIGHT_ENERGY := 0.42
const SHADOW_TEXTURE_SCALE := 6.0
const LIGHT_COLOR := Color("#c8ed77")
# ponytail: cap dynamic shadow maps at two; raise only if profiling supports it.
const SHADOW_LIGHT_COUNT := 2
const SHADOW_LIGHT_MASK := 2
const SHADOW_COLOR := Color(0.02, 0.04, 0.02, 0.55)
const SHADOW_SCENERY_RADIUS := 96.0
const SHADOW_OCCLUDER_GROUP := &"firefly_shadow_occluders"
const FIREFLY_SPOTS: Array[Vector2] = [
	Vector2(160, 143),
	Vector2(65, 220),
	Vector2(269, 245),
	Vector2(-105, 247),
	Vector2(-367, 174),
	Vector2(-411, -253),
	Vector2(-336, 559),
	Vector2(393, -66),
	Vector2(554, 216),
	Vector2(920, 143),
	Vector2(1040, -224),
	Vector2(909, 703),
]

class Firefly:
	var anchor: Vector2
	var spot: Vector2
	var phase := 0.0
	var light: PointLight2D

var fireflies: Array[Firefly] = []
var _elapsed := 0.0
var _night_activity := 0.0
var _shadow_occluders: Array[Node2D] = []

func _ready() -> void:
	z_index = 1
	visible = false
	set_process(false)
	for node: Node in get_tree().get_nodes_in_group(SHADOW_OCCLUDER_GROUP):
		if node is Node2D and get_parent().is_ancestor_of(node):
			_shadow_occluders.append(node as Node2D)
	var light_texture := _make_light_texture()
	for index in FIREFLY_SPOTS.size():
		var firefly := Firefly.new()
		firefly.anchor = FIREFLY_SPOTS[index]
		firefly.spot = firefly.anchor
		firefly.phase = float(index) * 1.73
		var light := PointLight2D.new()
		light.name = "FireflyLight%d" % (index + 1)
		light.texture = light_texture
		light.texture_scale = LIGHT_TEXTURE_SCALE
		light.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		light.color = LIGHT_COLOR
		light.energy = 0.0
		light.shadow_enabled = false
		light.shadow_color = SHADOW_COLOR
		light.shadow_item_cull_mask = SHADOW_LIGHT_MASK
		light.position = firefly.spot
		add_child(light)
		firefly.light = light
		fireflies.append(firefly)
	queue_redraw()

func set_world_minute(world_minute: int) -> void:
	_night_activity = activity_for_minute(world_minute)
	visible = _night_activity > 0.0
	set_process(visible)
	_update_lights()
	queue_redraw()

func step(delta: float) -> void:
	if _night_activity <= 0.0:
		return
	_elapsed = fposmod(_elapsed + delta, 4096.0)
	for firefly in fireflies:
		var drift_phase := _elapsed * 0.34 + firefly.phase
		var drift := Vector2(sin(drift_phase) * 6.0, sin(drift_phase * 0.73 + firefly.phase) * 3.0)
		firefly.spot = (firefly.anchor + drift).round()
		firefly.light.position = firefly.spot
		firefly.light.energy = LIGHT_ENERGY * _night_activity * _pulse(firefly)
	_update_shadow_budget()
	queue_redraw()

func _process(delta: float) -> void:
	step(delta)

func _draw() -> void:
	if _night_activity <= 0.0:
		return
	for firefly in fireflies:
		var glow := _night_activity * _pulse(firefly)
		var point := firefly.spot
		draw_rect(Rect2(point + Vector2(-2, -1), Vector2(4, 3)),
			Color(0.64, 0.83, 0.36, glow * 0.20))
		draw_rect(Rect2(point + Vector2(-1, -1), Vector2(2, 2)),
			Color(0.78, 0.94, 0.52, glow * 0.82))
		draw_rect(Rect2(point, Vector2.ONE), Color(1.0, 0.98, 0.75, glow))
		draw_rect(Rect2(point + Vector2(1, -2), Vector2.ONE),
			Color(0.88, 0.96, 0.60, glow * 0.68))

static func activity_for_minute(world_minute: int) -> float:
	var minute_of_day := posmod(world_minute, MINUTES_PER_DAY)
	if minute_of_day <= DAWN_FADE_START:
		return 1.0
	if minute_of_day < DAYLIGHT_START:
		return 1.0 - smoothstep(float(DAWN_FADE_START), float(DAYLIGHT_START), float(minute_of_day))
	if minute_of_day < DUSK_FADE_START:
		return 0.0
	if minute_of_day < NIGHT_START:
		return smoothstep(float(DUSK_FADE_START), float(NIGHT_START), float(minute_of_day))
	return 1.0

func _update_lights() -> void:
	for firefly in fireflies:
		firefly.light.energy = LIGHT_ENERGY * _night_activity * _pulse(firefly)
	_update_shadow_budget()

func _update_shadow_budget() -> void:
	var first_index := -1
	var second_index := -1
	var first_distance := INF
	var second_distance := INF
	var camera := get_viewport().get_camera_2d()
	var center := camera.global_position if camera != null else Vector2.ZERO
	if _night_activity > 0.0:
		for index in fireflies.size():
			var light_position: Vector2 = fireflies[index].light.global_position
			if not _shadow_occluders.is_empty():
				var scenery_distance := INF
				for occluder in _shadow_occluders:
					scenery_distance = minf(scenery_distance,
						light_position.distance_squared_to(occluder.global_position))
				if scenery_distance > SHADOW_SCENERY_RADIUS * SHADOW_SCENERY_RADIUS:
					continue
			var distance := light_position.distance_squared_to(center)
			if distance < first_distance:
				second_index = first_index
				second_distance = first_distance
				first_index = index
				first_distance = distance
			elif distance < second_distance:
				second_index = index
				second_distance = distance
	for index in fireflies.size():
		var shadow_enabled := index == first_index or index == second_index
		fireflies[index].light.shadow_enabled = shadow_enabled
		fireflies[index].light.texture_scale = SHADOW_TEXTURE_SCALE if shadow_enabled else LIGHT_TEXTURE_SCALE
		var energy := SHADOW_LIGHT_ENERGY if shadow_enabled else LIGHT_ENERGY
		fireflies[index].light.energy = energy * _night_activity * _pulse(fireflies[index])

func _pulse(firefly: Firefly) -> float:
	return 0.82 + 0.18 * (0.5 + 0.5 * sin(_elapsed * 1.15 + firefly.phase))

func _make_light_texture() -> GradientTexture2D:
	var gradient := Gradient.new()
	gradient.colors = PackedColorArray([Color.WHITE, Color(1.0, 1.0, 1.0, 0.0)])
	gradient.offsets = PackedFloat32Array([0.0, 1.0])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.width = 32
	texture.height = 32
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	return texture
