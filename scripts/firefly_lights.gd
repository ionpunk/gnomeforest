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
const LIGHT_COLOR := Color("#c8ed77")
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

func _ready() -> void:
	z_index = 1
	visible = false
	set_process(false)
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
