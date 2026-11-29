class_name GladeWeatherCycle
extends Node2D

const TERRAIN := preload("res://scripts/glade_terrain.gd")
const POND := preload("res://scripts/glade_pond.gd")
const WEATHER_ART := preload("res://art/weather.png")
const MINUTES_PER_DAY := 1440
const TRANSITION_MINUTES := 30
const WEATHER_BY_WEEKDAY: Array[int] = [0, 0, 1, 0, 2, 1, 2]
const MIST_FRAME_SIZE := Vector2(128, 48)
const MIST_SIZE := Vector2(192, 72)
const MIST_GRID := Vector2i(7, 7)
const DRIZZLE_GRID := Vector2i(30, 22)
const DROP_RECT := Rect2(0, 48, 4, 9)
const DROP_TRAVEL := Vector2(-36, 96)
const SPLASH_SIZE := Vector2(7, 5)
const SPLASH_FRAME_TIME := 0.075
const HUT_ROOF_RECEIVER := Rect2(100, 34, 88, 44)
const HUT_ROOF_HEIGHT := 20.0
const POND_WATER_HEIGHT := 3.0

enum WeatherType { CLEAR, MIST, DRIZZLE }
enum RainSurface { GROUND, HUT_ROOF, POND_WATER }

var weather_type := WeatherType.CLEAR
var intensity := 0.0
var manual_override := false
var _animation_time := 0.0
var _redraw_clock := 0.0
var _mist_origins: PackedVector2Array
var _rain_impacts: PackedVector2Array
var _rain_surface_types: PackedByteArray
var _rain_surface_heights: PackedFloat32Array

func _ready() -> void:
	z_index = 8
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_mist_origins = _distribute_points(MIST_GRID, 814)
	_rain_impacts = _distribute_points(DRIZZLE_GRID, 302)
	_rain_surface_types.resize(_rain_impacts.size())
	_rain_surface_heights.resize(_rain_impacts.size())
	for index in _rain_impacts.size():
		var surface := rain_surface_at(_rain_impacts[index])
		_rain_surface_types[index] = int(surface.type)
		_rain_surface_heights[index] = float(surface.height)
	set_process(true)

func rain_surface_at(point: Vector2) -> Dictionary:
	var candidates: Array[Dictionary] = []
	if HUT_ROOF_RECEIVER.has_point(point):
		candidates.append({"type": RainSurface.HUT_ROOF, "height": HUT_ROOF_HEIGHT})
	if POND.contains_water(point):
		candidates.append({"type": RainSurface.POND_WATER, "height": POND_WATER_HEIGHT})
	return highest_rain_surface(candidates)

static func highest_rain_surface(candidates: Array[Dictionary]) -> Dictionary:
	var highest := {"type": RainSurface.GROUND, "height": 0.0}
	for candidate in candidates:
		if float(candidate.get("height", 0.0)) > float(highest.height):
			highest = candidate
	return highest

func rain_impact_position(index: int) -> Vector2:
	if index < 0 or index >= _rain_impacts.size():
		return Vector2.ZERO
	return _rain_impacts[index] - Vector2(0, _rain_surface_heights[index])

func _distribute_points(grid: Vector2i, seed_value: int) -> PackedVector2Array:
	var bounds: Rect2 = TERRAIN.WORLD_BOUNDS
	var spacing := bounds.size / Vector2(grid)
	var points := PackedVector2Array()
	var random := RandomNumberGenerator.new()
	random.seed = seed_value
	for y in grid.y:
		for x in grid.x:
			var offset := Vector2(random.randf_range(0.12, 0.88), random.randf_range(0.12, 0.88))
			points.append(bounds.position + (Vector2(x, y) + offset) * spacing)
	return points

func set_world_minute(world_minute: int) -> void:
	if manual_override:
		return
	var day_number: int = maxi(0, world_minute / MINUTES_PER_DAY)
	weather_type = weather_for_day(day_number)
	var minute_of_day: int = posmod(world_minute, MINUTES_PER_DAY)
	var fade_in: float = clampf(float(minute_of_day) / TRANSITION_MINUTES, 0.0, 1.0)
	var fade_out: float = clampf(float(MINUTES_PER_DAY - minute_of_day) / TRANSITION_MINUTES, 0.0, 1.0)
	intensity = minf(fade_in, fade_out) if weather_type != WeatherType.CLEAR else 0.0
	visible = intensity > 0.0
	queue_redraw()

func set_manual_weather(selected_weather: int) -> void:
	if selected_weather < WeatherType.CLEAR or selected_weather > WeatherType.DRIZZLE:
		return
	manual_override = true
	weather_type = selected_weather
	intensity = 0.0 if weather_type == WeatherType.CLEAR else 1.0
	visible = intensity > 0.0
	queue_redraw()

func resume_natural_weather(world_minute: int) -> void:
	manual_override = false
	set_world_minute(world_minute)

static func weather_name(selected_weather: int) -> String:
	match selected_weather:
		WeatherType.CLEAR:
			return "clear skies"
		WeatherType.MIST:
			return "soft mist"
		WeatherType.DRIZZLE:
			return "gentle drizzle"
	return "unknown weather"

static func weather_for_day(day_number: int) -> int:
	return WEATHER_BY_WEEKDAY[posmod(day_number, WEATHER_BY_WEEKDAY.size())]

static func forecast_for_minute(world_minute: int) -> String:
	var current_day: int = maxi(0, world_minute / MINUTES_PER_DAY)
	var tomorrow := weather_for_day(current_day + 1)
	var descriptions: Array[String] = ["clear skies", "soft mist", "gentle drizzle"]
	var description: String = descriptions[tomorrow]
	return "Tomorrow's grove-weather hint: %s.\nA gentle offline pattern, not a promise." % description

func _process(delta: float) -> void:
	if not visible:
		return
	_animation_time += delta
	_redraw_clock += delta
	if _redraw_clock >= 0.033:
		_redraw_clock = fmod(_redraw_clock, 0.033)
		queue_redraw()

func _draw() -> void:
	if intensity <= 0.0:
		return
	if weather_type == WeatherType.MIST:
		_draw_mist()
	elif weather_type == WeatherType.DRIZZLE:
		_draw_drizzle()

func _draw_mist() -> void:
	var bounds: Rect2 = TERRAIN.WORLD_BOUNDS.grow(MIST_SIZE.x * 0.5)
	for index in _mist_origins.size():
		var phase := float(index) * 2.4 + _animation_time * 0.16
		var position_x := bounds.position.x + fposmod(
			_mist_origins[index].x - bounds.position.x + _animation_time * (4.0 + index % 3),
			bounds.size.x)
		var center := Vector2(position_x, _mist_origins[index].y + sin(phase) * 14.0)
		var source := Rect2(Vector2(MIST_FRAME_SIZE.x * (index % 3), 0), MIST_FRAME_SIZE)
		var opacity := (0.72 + cos(phase) * 0.24) * intensity
		draw_texture_rect_region(WEATHER_ART, Rect2((center - MIST_SIZE * 0.5).round(), MIST_SIZE),
			source, Color(1, 1, 1, opacity))

func _draw_drizzle() -> void:
	for index in _rain_impacts.size():
		var fall_time := 0.72 + (index % 7) * 0.036
		var cycle := fposmod(_animation_time + index * 0.397, fall_time + 0.28)
		var impact := rain_impact_position(index)
		if cycle < fall_time:
			var point := (impact - DROP_TRAVEL * (1.0 - cycle / fall_time)).round()
			var opacity := smoothstep(0.0, 0.12, cycle) * intensity
			draw_texture_rect_region(WEATHER_ART, Rect2(point - Vector2(0, 8), DROP_RECT.size),
				DROP_RECT, Color(1, 1, 1, opacity))
		elif index % 3 == 0:
			var frame := int((cycle - fall_time) / SPLASH_FRAME_TIME)
			if frame < 3:
				var source := Rect2(Vector2(8 + frame * SPLASH_SIZE.x, 48), SPLASH_SIZE)
				var tint := Color(1, 1, 1, intensity)
				if _rain_surface_types[index] == RainSurface.POND_WATER:
					tint = Color(0.68, 0.92, 0.96, intensity)
				draw_texture_rect_region(WEATHER_ART, Rect2(impact.round() - Vector2(3, 3), SPLASH_SIZE),
					source, tint)
