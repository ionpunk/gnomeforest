extends Node2D

const WEATHER := preload("res://scripts/weather_cycle.gd")
const WORM_STRIP := preload("res://art/surface_worms.png")
const AFTER_RAIN_MINUTES := 24
const BURROW_MINUTES := 6
const FRAME_SIZE := Vector2i(16, 10)
const WRIGGLE_FRAMES := 6
const HEAD_PIXEL := Vector2(3, 5)
const GROUND_SPOTS: Array[Vector2] = [
	Vector2(174, 161), Vector2(215, 207), Vector2(294, 168),
	Vector2(-110, 236), Vector2(264, 363), Vector2(570, 422), Vector2(672, 188),
]

enum State { UNDERGROUND, IN_RAIN, AFTER_RAIN }

static var _shared_frames: SpriteFrames

var state := State.UNDERGROUND
var exposed_length := 0.0
var worms: Array[AnimatedSprite2D] = []
var _phase := 0.0

func _ready() -> void:
	if _shared_frames == null:
		_shared_frames = _make_frames()
	for index in GROUND_SPOTS.size():
		var worm := AnimatedSprite2D.new()
		worm.name = "Worm%d" % (index + 1)
		worm.sprite_frames = _shared_frames
		worm.offset = Vector2(FRAME_SIZE) * 0.5 - HEAD_PIXEL
		worm.scale.x = 1.0 if index % 2 == 0 else -1.0
		worm.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		add_child(worm)
		worms.append(worm)
	_position_worms()
	_sync_sprites()

func set_world_minute(minute: int, weather: GladeWeatherCycle) -> void:
	var day := maxi(0, minute / WEATHER.MINUTES_PER_DAY)
	var minute_of_day := posmod(minute, WEATHER.MINUTES_PER_DAY)
	if weather.weather_type == WEATHER.WeatherType.DRIZZLE and weather.intensity > 0.0:
		state = State.IN_RAIN
		exposed_length = 1.0
	elif day > 0 and minute_of_day < AFTER_RAIN_MINUTES and WEATHER.weather_for_day(day - 1) == WEATHER.WeatherType.DRIZZLE:
		state = State.AFTER_RAIN
		exposed_length = minf(1.0, float(AFTER_RAIN_MINUTES - minute_of_day) / BURROW_MINUTES)
	else:
		state = State.UNDERGROUND
		exposed_length = 0.0
	_sync_sprites()

func _sync_sprites() -> void:
	visible = state != State.UNDERGROUND
	set_process(visible)
	for index in worms.size():
		var worm := worms[index]
		if not visible:
			worm.stop()
		elif exposed_length < 1.0:
			worm.stop()
			worm.animation = &"burrow"
			var remaining := clampi(roundi(exposed_length * BURROW_MINUTES), 1, BURROW_MINUTES)
			worm.set_frame_and_progress(BURROW_MINUTES - remaining, 0.0)
		elif worm.animation != &"wriggle" or not worm.is_playing():
			worm.play(&"wriggle")
			worm.set_frame_and_progress(index % WRIGGLE_FRAMES, 0.0)

func _process(delta: float) -> void:
	_phase = fposmod(_phase + delta, TAU * 4.0)
	_position_worms()

func _position_worms() -> void:
	for index in worms.size():
		var phase := _phase + float(index) * 1.7
		var drift := Vector2(sin(phase * 0.75) * 7.0, cos(phase * 0.5) * 3.0)
		worms[index].position = (GROUND_SPOTS[index] + drift).round()

static func _make_frames() -> SpriteFrames:
	var frames := SpriteFrames.new()
	frames.remove_animation(&"default")
	frames.add_animation(&"wriggle")
	frames.set_animation_speed(&"wriggle", 7.0)
	frames.add_animation(&"burrow")
	frames.set_animation_loop(&"burrow", false)
	for index in WRIGGLE_FRAMES + BURROW_MINUTES:
		var tile := AtlasTexture.new()
		tile.atlas = WORM_STRIP
		tile.region = Rect2(index * FRAME_SIZE.x, 0, FRAME_SIZE.x, FRAME_SIZE.y)
		tile.filter_clip = true
		frames.add_frame(&"wriggle" if index < WRIGGLE_FRAMES else &"burrow", tile)
	return frames
