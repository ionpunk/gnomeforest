extends SceneTree

const GLADE := preload("res://glade.tscn")
const WEATHER := preload("res://scripts/weather_cycle.gd")

var failed := 0

func _initialize() -> void:
	await process_frame
	var directory := "user://dev-tools-weather-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1200, 760)
	root.add_child(viewport)
	var glade := GLADE.instantiate() as Control
	glade.settings_file.directory = directory
	viewport.add_child(glade)
	await process_frame
	await process_frame
	glade.world._interactive = false
	_check_ui(glade, viewport)
	_check_manual_weather(glade)
	for size in [Vector2i(1200, 760), Vector2i(1600, 900)]:
		viewport.size = size
		await process_frame
		await process_frame
		glade._set_dev_tools_visible(true)
		await process_frame
		var panel: Rect2 = glade.dev_tools.panel.get_global_rect()
		var bounds := Rect2(Vector2.ZERO, Vector2(size))
		check(bounds.encloses(panel), "Dev tools panel fits at %s" % size)
		glade._set_dev_tools_visible(false)
	glade.free()
	viewport.free()
	for path in DirAccess.get_files_at(directory):
		DirAccess.remove_absolute(directory.path_join(path))
	DirAccess.remove_absolute(directory)
	print("Dev tools weather smoke: %d failed" % failed)
	quit(1 if failed > 0 else 0)

func _check_ui(glade: Control, viewport: Viewport) -> void:
	check(glade.dev_tools.button.get_parent() == glade.observation_button.get_parent()
		and glade.dev_tools.button.position.x > glade.observation_button.position.x,
		"Dev tools button sits beside Observe in the top-left action row")
	glade._set_dev_tools_visible(true)
	check(glade.dev_tools.panel.visible and glade.dev_tools.weather_option.item_count == 4
		and glade.dev_tools.weather_option.get_item_text(0) == "Natural weather"
		and glade.dev_tools.weather_option.get_item_text(3) == "Gentle drizzle",
		"Dev tools offers manual weather choices and a natural-cycle reset")
	check(viewport.gui_get_focus_owner() == glade.dev_tools.sun_angle_slider,
		"opening Dev tools focuses its sun-angle control")
	glade._set_dev_tools_visible(false)
	check(not glade.dev_tools.panel.visible and viewport.gui_get_focus_owner() == glade.dev_tools.button,
		"closing Dev tools restores focus to its button")

func _check_manual_weather(glade: Control) -> void:
	var world: GladeWorld = glade.world
	world.minute = 5 * world.DAY + 60
	world._refresh_decor()
	check(world.weather_cycle.weather_type == WEATHER.WeatherType.MIST,
		"the test minute starts in the deterministic mist cycle")
	var option: OptionButton = glade.dev_tools.weather_option
	option.select(1)
	option.item_selected.emit(1)
	check(world.weather_cycle.manual_override and world.weather_cycle.weather_type == WEATHER.WeatherType.CLEAR
		and is_zero_approx(world.weather_cycle.intensity) and not world.weather_cycle.visible,
		"manual clear weather immediately removes the overlay")
	option.select(2)
	option.item_selected.emit(2)
	check(world.weather_cycle.manual_override and world.weather_cycle.weather_type == WEATHER.WeatherType.MIST
		and is_equal_approx(world.weather_cycle.intensity, 1.0) and world.weather_cycle.visible,
		"manual mist immediately reaches full visual intensity")
	option.select(3)
	option.item_selected.emit(3)
	check(world.weather_cycle.weather_type == WEATHER.WeatherType.DRIZZLE
		and is_equal_approx(world.weather_cycle.intensity, 1.0) and world.surface_worms.visible,
		"manual drizzle applies the rain visuals and surface-worm response")
	check(glade.weather_forecast.text.contains("Current weather: gentle drizzle (manual)"),
		"the forecast identifies the manually selected current weather")
	option.select(0)
	option.item_selected.emit(0)
	check(not world.weather_cycle.manual_override and world.weather_cycle.weather_type == WEATHER.WeatherType.MIST
		and world.weather_cycle.visible,
		"natural weather restores the clock-driven state")
	check(world.persist() and not world.journal.read("world").has("manual_weather"),
		"manual weather does not become saved world state")

func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failed += 1
		push_error("FAIL " + label)
