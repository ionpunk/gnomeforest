extends SceneTree

const WEATHER := preload("res://scripts/weather_cycle.gd")
const WORLD := preload("res://scripts/world.gd")

var passed := 0
var failed := 0

func _initialize() -> void:
	var weather := WEATHER.new() as GladeWeatherCycle
	root.add_child(weather)
	await process_frame
	var roof := weather.rain_surface_at(Vector2(144, 56))
	check(roof.type == WEATHER.RainSurface.HUT_ROOF
		and is_equal_approx(roof.height, WEATHER.HUT_ROOF_HEIGHT),
		"hut roof receives drizzle at its authored height")
	check(weather.rain_surface_at(WEATHER.HUT_ROOF_RECEIVER.position).type == WEATHER.RainSurface.HUT_ROOF,
		"the roof receiver includes its northwest boundary")
	check(weather.rain_surface_at(WEATHER.HUT_ROOF_RECEIVER.end).type == WEATHER.RainSurface.GROUND,
		"the roof receiver excludes its southeast boundary")
	check(weather.rain_surface_at(Vector2(99, 56)).type == WEATHER.RainSurface.GROUND,
		"a point outside the roof falls back to exposed ground")

	var pond_center := Vector2(834, 56)
	check(weather.rain_surface_at(pond_center).type == WEATHER.RainSurface.POND_WATER,
		"pond water receives ripples inside the current water polygon")
	check(weather.rain_surface_at(Vector2(702, 20)).type == WEATHER.RainSurface.GROUND,
		"the bank inside the pond bounds but outside its mask receives ground splashes")
	check(weather.rain_surface_at(Vector2(980, 56)).type == WEATHER.RainSurface.GROUND,
		"the point beyond the pond bounds receives ground splashes")

	var overlapping := WEATHER.highest_rain_surface([
		{"type": WEATHER.RainSurface.POND_WATER, "height": WEATHER.POND_WATER_HEIGHT},
		{"type": WEATHER.RainSurface.HUT_ROOF, "height": WEATHER.HUT_ROOF_HEIGHT},
	])
	check(overlapping.type == WEATHER.RainSurface.HUT_ROOF,
		"overlapping receivers select the highest surface regardless of list order")
	check(is_equal_approx(weather.rain_impact_position(0).x, weather._rain_impacts[0].x)
		and weather.rain_impact_position(0).y <= weather._rain_impacts[0].y,
		"each rain stroke ends at its cached projected receiver position")

	var second := WEATHER.new() as GladeWeatherCycle
	root.add_child(second)
	await process_frame
	check(weather._rain_impacts == second._rain_impacts
		and weather._rain_surface_types == second._rain_surface_types
		and weather._rain_surface_heights == second._rain_surface_heights,
		"impact positions and receiver selections remain deterministic")
	var counts := PackedInt32Array([0, 0, 0])
	for surface_type in weather._rain_surface_types:
		counts[surface_type] += 1
	check(counts[WEATHER.RainSurface.HUT_ROOF] > 0
		and counts[WEATHER.RainSurface.POND_WATER] > 0
		and counts[WEATHER.RainSurface.GROUND] > 0,
		"the fixed drizzle fixture contains roof, water, and exposed-ground impacts")

	weather.set_manual_weather(WEATHER.WeatherType.CLEAR)
	check(weather.weather_type == WEATHER.WeatherType.CLEAR and not weather.visible,
		"manual clear weather hides all rain impacts")
	weather.set_manual_weather(WEATHER.WeatherType.MIST)
	check(weather.weather_type == WEATHER.WeatherType.MIST and weather.visible,
		"mist keeps its existing non-rain presentation")
	weather.set_manual_weather(WEATHER.WeatherType.DRIZZLE)
	check(weather.weather_type == WEATHER.WeatherType.DRIZZLE and weather.visible,
		"manual drizzle activates the receiver-aware rain pass")
	weather.resume_natural_weather(4 * WEATHER.MINUTES_PER_DAY + 60)
	check(not weather.manual_override and weather.weather_type == WEATHER.WeatherType.DRIZZLE,
		"natural drizzle resumes from the deterministic world clock")
	var animation_before_pause := weather._animation_time
	paused = true
	await process_frame
	await process_frame
	check(is_equal_approx(weather._animation_time, animation_before_pause),
		"drizzle animation remains paused with the scene tree")
	paused = false
	await process_frame
	check(weather._animation_time > animation_before_pause,
		"drizzle animation resumes when the scene tree unpauses")

	weather.free()
	second.free()
	var directory := "user://drizzle-reopen-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var world := WORLD.new() as GladeWorld
	root.add_child(world)
	world.open_world(directory, false)
	world.minute = 4 * WEATHER.MINUTES_PER_DAY + 60
	world._refresh_decor()
	check(world.weather_cycle.weather_type == WEATHER.WeatherType.DRIZZLE,
		"the natural world clock selects drizzle before saving")
	check(world.persist(), "save the world while natural drizzle is active")
	world.free()
	var reopened := WORLD.new() as GladeWorld
	root.add_child(reopened)
	reopened.open_world(directory, false)
	check(reopened.weather_cycle.weather_type == WEATHER.WeatherType.DRIZZLE,
		"reopening restores drizzle from the saved world minute")
	reopened.free()
	for filename in DirAccess.get_files_at(directory):
		DirAccess.remove_absolute(directory.path_join(filename))
	DirAccess.remove_absolute(directory)
	print("Drizzle surfaces smoke: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)

func check(condition: bool, label: String) -> void:
	if condition:
		passed += 1
		print("PASS ", label)
	else:
		failed += 1
		push_error("FAIL " + label)
