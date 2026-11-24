extends SceneTree

const AMBIENCE := preload("res://scripts/region_ambience.gd")
const GLADE := preload("res://glade.tscn")

var failed := 0

func _initialize() -> void:
	_check_profiles()
	await _check_settings_and_pause()
	print("Region ambience smoke: %d failed" % failed)
	quit(1 if failed > 0 else 0)

func _check_profiles() -> void:
	var clear_day := AMBIENCE.profile("Glade", 720, AMBIENCE.WEATHER_CLEAR)
	var clear_night := AMBIENCE.profile("Glade", 60, AMBIENCE.WEATHER_CLEAR)
	var rainy_day := AMBIENCE.profile("Glade", 720, AMBIENCE.WEATHER_DRIZZLE)
	var pond_day := AMBIENCE.profile("Pond", 720, AMBIENCE.WEATHER_CLEAR)
	var fernlight_day := AMBIENCE.equalizer_bands("Fernlight Grove", 720, AMBIENCE.WEATHER_CLEAR)
	var fern_marsh_day := AMBIENCE.equalizer_bands("Fern marsh", 720, AMBIENCE.WEATHER_CLEAR)
	check(clear_day == AMBIENCE.profile("Glade", 720, AMBIENCE.WEATHER_CLEAR),
		"region, time and weather resolve deterministically")
	check(clear_day != clear_night and clear_day != rainy_day and clear_day != pond_day,
		"time, weather and region select distinct profile labels")
	var glade_bands := AMBIENCE.equalizer_bands("Glade", 720, AMBIENCE.WEATHER_CLEAR)
	var night_bands := AMBIENCE.equalizer_bands("Glade", 60, AMBIENCE.WEATHER_CLEAR)
	var rain_bands := AMBIENCE.equalizer_bands("Glade", 720, AMBIENCE.WEATHER_DRIZZLE)
	var pond_bands := AMBIENCE.equalizer_bands("Pond", 720, AMBIENCE.WEATHER_CLEAR)
	check(glade_bands != night_bands and glade_bands != rain_bands and glade_bands != pond_bands,
		"EQ profile differs by daypart, weather and region")
	check(fernlight_day == fern_marsh_day,
		"Fernlight Grove reuses the existing fernland ambience profile")
	check(AMBIENCE.gain("Glade", 720, AMBIENCE.WEATHER_CLEAR) > AMBIENCE.gain("Glade", 60, AMBIENCE.WEATHER_CLEAR)
		and AMBIENCE.gain("Glade", 720, AMBIENCE.WEATHER_CLEAR) > AMBIENCE.gain("Deep forest", 720, AMBIENCE.WEATHER_CLEAR),
		"level is quieter at night and away from the brook")

func _check_settings_and_pause() -> void:
	var directory := "user://region-ambience-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var glade := GLADE.instantiate()
	glade.settings_file.directory = directory
	root.add_child(glade)
	await process_frame
	check(glade.ambience_eq is AudioEffectEQ6 and glade.brook_audio.bus == &"Ambience",
		"brook ambience uses its dedicated EQ and Ambience bus")
	var ambience_bus := AudioServer.get_bus_index(&"Ambience")
	var effect_count: int = AudioServer.get_bus_effect_count(ambience_bus)
	glade.settings_panel.open()
	glade.settings_panel.brook_ambience_field.button_pressed = true
	glade.settings_panel.ambience_volume_field.value = 0.42
	glade.settings_panel.sfx_volume_field.value = 0.0
	glade.settings_panel.dialog.confirmed.emit()
	var saved: Dictionary = glade.settings_file.read("settings")
	check(bool(saved.get("brook_ambience", false)) and is_equal_approx(float(saved.get("ambience_volume", -1)), 0.42)
		and is_equal_approx(float(saved.get("sfx_volume", -1)), 0.0),
		"ambience and SFX values persist independently")
	var sfx_bus := AudioServer.get_bus_index(&"SFX")
	check(not AudioServer.is_bus_mute(ambience_bus) and is_equal_approx(AudioServer.get_bus_volume_linear(ambience_bus), 0.42)
		and AudioServer.is_bus_mute(sfx_bus), "each slider controls only its own bus and zero mutes")
	var paused_minute: int = glade.world.minute
	glade.pause_button.pressed.emit()
	await create_timer(0.7).timeout
	check(glade.is_paused and glade.world.minute == paused_minute,
		"pause freezes the world clock that drives the ambience profile")
	var frozen_profile: String = glade.ambience_profile
	await process_frame
	check(glade.ambience_profile == frozen_profile, "paused time keeps the ambience profile stable")
	glade.queue_free()
	await process_frame
	var reopened := GLADE.instantiate()
	reopened.settings_file.directory = directory
	root.add_child(reopened)
	await process_frame
	reopened.settings_panel.open()
	check(is_equal_approx(reopened.settings_panel.ambience_volume_field.value, 0.42)
		and is_equal_approx(reopened.settings_panel.sfx_volume_field.value, 0.0)
		and reopened.brook_ambience_enabled, "saved ambience controls restore on reopen")
	check(AudioServer.get_bus_effect_count(ambience_bus) == effect_count,
		"reopening reuses the ambience EQ instead of stacking effects")
	reopened.queue_free()
	await process_frame
	for path in DirAccess.get_files_at(directory):
		DirAccess.remove_absolute(directory.path_join(path))
	DirAccess.remove_absolute(directory)

func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failed += 1
		push_error("FAIL " + label)
