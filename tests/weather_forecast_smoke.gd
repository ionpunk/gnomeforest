extends SceneTree

const WORLD := preload("res://scripts/world.gd")
const GLADE := preload("res://glade.tscn")
const WEATHER := preload("res://scripts/weather_cycle.gd")

var passed := 0
var failed := 0

func _initialize() -> void:
	await process_frame
	check(WEATHER.forecast_for_minute(0).contains("clear skies"),
		"the first day's forecast follows the deterministic schedule")
	check(WEATHER.forecast_for_minute(3 * 1440).contains("gentle drizzle"),
		"the forecast names tomorrow's scheduled drizzle")
	check(WEATHER.forecast_for_minute(3 * 1440) == WEATHER.forecast_for_minute(10 * 1440),
		"forecasts repeat with the offline seven-day weather rhythm")
	check(WEATHER.forecast_for_minute(1439).contains("clear skies")
		and WEATHER.forecast_for_minute(1440).contains("soft mist"),
		"forecast rolls over at glade midnight")
	check(WEATHER.forecast_for_minute(0).contains("not a promise"),
		"forecast text frames the pattern as a gentle hint")

	var directory := "user://weather-forecast-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var legacy := GladeJournal.new()
	legacy.directory = directory
	check(legacy.write("world", {"minute": 3 * 1440, "visits": 1,
		"saved_at": Time.get_unix_time_from_system() + 3600.0}),
		"write a legacy-style save without forecast fields")
	var world: GladeWorld = WORLD.new()
	root.add_child(world)
	world.open_world(directory, false)
	var legacy_forecast: String = WEATHER.forecast_for_minute(world.minute)
	check(int(world.minute / 1440) == 3 and legacy_forecast.contains("gentle drizzle"),
		"legacy save derives tomorrow's forecast from its saved minute")
	check(not legacy.read("world").has("forecast"), "forecast does not add persistent save state")
	var before_minute: int = world.minute
	var before_position: Vector2 = world.cast[0].position
	WEATHER.forecast_for_minute(world.minute)
	check(world.minute == before_minute and world.cast[0].position == before_position,
		"forecast lookup leaves the offline simulation unchanged")
	world.free()

	var glade := GLADE.instantiate() as Control
	var settings: GladeJournal = glade.get("settings_file")
	settings.directory = directory.path_join("ui")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(settings.directory))
	root.add_child(glade)
	await process_frame
	var forecast_label := glade.find_child("WeatherForecast", true, false) as Label
	check(forecast_label != null and forecast_label.autowrap_mode == TextServer.AUTOWRAP_WORD_SMART,
		"glade information shows a wrapping forecast label")
	if forecast_label != null:
		for viewport_size in [Vector2(1200, 760), Vector2(1600, 900)]:
			glade.size = viewport_size
			glade.get("info_panel").show()
			await process_frame
			check(forecast_label.size.x > 0.0 and forecast_label.size.y >= 36.0
				and forecast_label.get_global_rect().end.x <= viewport_size.x,
				"forecast text stays readable and within the %dx%d layout" % [int(viewport_size.x), int(viewport_size.y)])
	glade.queue_free()
	await process_frame
	print("Weather forecast smoke: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)

func check(condition: bool, label: String) -> void:
	if condition:
		passed += 1
		print("PASS ", label)
	else:
		failed += 1
		push_error("FAIL " + label)
