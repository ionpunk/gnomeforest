extends SceneTree

const FIREFLY_LIGHTS := preload("res://scripts/firefly_lights.gd")
const JOURNAL := preload("res://scripts/journal.gd")

var failed := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	await process_frame
	_check_firefly_lights()
	print("Firefly lights smoke: %d failed" % failed)
	quit(1 if failed > 0 else 0)

func _check_firefly_lights() -> void:
	var directory := "user://firefly-lights-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var camera := Camera2D.new()
	root.add_child(camera)
	camera.make_current()
	camera.position = Vector2(208, 152)
	var lights: FIREFLY_LIGHTS = FIREFLY_LIGHTS.new()
	root.add_child(lights)
	check(lights.get_child_count() == FIREFLY_LIGHTS.FIREFLY_SPOTS.size()
		and lights.fireflies.size() == FIREFLY_LIGHTS.FIREFLY_SPOTS.size(),
		"the forest uses a small, fixed set of fireflies")

	var visual_only := true
	for child: Node in lights.get_children():
		visual_only = visual_only and child is PointLight2D
	check(visual_only, "fireflies add lights without collision objects")

	check(is_equal_approx(FIREFLY_LIGHTS.activity_for_minute(0), 1.0)
		and is_equal_approx(FIREFLY_LIGHTS.activity_for_minute(1440), 1.0)
		and is_equal_approx(FIREFLY_LIGHTS.activity_for_minute(-1), 1.0),
		"night activity wraps cleanly across midnight")
	check(is_equal_approx(FIREFLY_LIGHTS.activity_for_minute(310), 1.0)
		and FIREFLY_LIGHTS.activity_for_minute(390) > 0.0
		and FIREFLY_LIGHTS.activity_for_minute(390) < 1.0
		and is_zero_approx(FIREFLY_LIGHTS.activity_for_minute(470)),
		"firefly light fades out through dawn and is absent by daylight")
	check(is_zero_approx(FIREFLY_LIGHTS.activity_for_minute(720))
		and is_zero_approx(FIREFLY_LIGHTS.activity_for_minute(1060))
		and FIREFLY_LIGHTS.activity_for_minute(1170) > 0.0
		and FIREFLY_LIGHTS.activity_for_minute(1170) < 1.0
		and is_equal_approx(FIREFLY_LIGHTS.activity_for_minute(1280), 1.0),
		"firefly light fades in through dusk and is full at night")

	lights.set_world_minute(720)
	check(not lights.visible and not lights.is_processing() and _lights_are_dark(lights),
		"the pixel fireflies and local lights are fully absent during the day")

	lights.set_world_minute(1170)
	check(lights.visible and lights.is_processing()
		and _lights_are_on(lights) and _lights_are_within_budgets(lights),
		"dusk fades each firefly within its light budget")
	check(_shadowed_light_indices(lights).size() == FIREFLY_LIGHTS.SHADOW_LIGHT_COUNT
		and _matches_nearest_shadow_lights(lights, camera.global_position),
		"the two fireflies nearest the camera use the bounded shadow budget")
	var shadow_scales_match := true
	for firefly in lights.fireflies:
		var expected_scale := FIREFLY_LIGHTS.SHADOW_TEXTURE_SCALE \
			if firefly.light.shadow_enabled else FIREFLY_LIGHTS.LIGHT_TEXTURE_SCALE
		shadow_scales_match = shadow_scales_match \
			and is_equal_approx(firefly.light.texture_scale, expected_scale)
	check(shadow_scales_match, "only shadow-budget lights use the larger local reach")
	var starting_spots: Array[Vector2] = []
	for firefly in lights.fireflies:
		starting_spots.append(firefly.spot)
	lights.step(0.8)
	var moved := false
	var pixel_aligned := true
	for index in lights.fireflies.size():
		moved = moved or lights.fireflies[index].spot != starting_spots[index]
		pixel_aligned = pixel_aligned and lights.fireflies[index].spot == lights.fireflies[index].spot.round()
		pixel_aligned = pixel_aligned and lights.fireflies[index].light.position == lights.fireflies[index].spot
	check(moved, "fireflies drift gently between pixel-aligned positions")
	check(pixel_aligned, "moving lights stay aligned to their native pixel positions")
	camera.position = FIREFLY_LIGHTS.FIREFLY_SPOTS[10]
	lights.step(0.0)
	check(_matches_nearest_shadow_lights(lights, camera.global_position),
		"the bounded shadow lights follow the camera across the forest")

	lights.set_world_minute(470)
	check(not lights.visible and not lights.is_processing() and _lights_are_dark(lights)
		and _shadowed_light_indices(lights).is_empty(),
		"dawn reaches complete absence of firefly light and shadows")

	_check_reopened_and_caught_up(directory)
	lights.free()
	camera.free()
	for file_name in DirAccess.get_files_at(directory):
		DirAccess.remove_absolute(directory.path_join(file_name))
	DirAccess.remove_absolute(directory)

func _check_reopened_and_caught_up(directory: String) -> void:
	var journal := JOURNAL.new()
	journal.directory = directory
	check(journal.write("world", {"minute": 1260}), "save a dusk world minute")
	var reopened_save := journal.read("world")
	var reopened := _lights_for_saved_minute(int(reopened_save.get("minute", 0)))
	check(reopened.visible and _lights_are_on(reopened),
		"reopening from the saved dusk minute restores active lights")
	reopened.free()

	check(journal.write("world", {"minute": 1040}), "save a pre-dusk world minute")
	var before_dusk := journal.read("world")
	var after_dusk_minute := int(before_dusk.get("minute", 0)) + 55
	var after_dusk := {"minute": after_dusk_minute}
	check(journal.write("world", after_dusk), "persist the post-dusk catch-up minute")
	var dusk_return := _lights_for_saved_minute(int(journal.read("world").get("minute", 0)))
	check(dusk_return.visible and _lights_are_on(dusk_return),
		"catch-up across dusk restores active firefly lights")
	dusk_return.free()

	check(journal.write("world", {"minute": 450}), "save a pre-dawn world minute")
	var before_dawn := journal.read("world")
	var after_dawn_minute := int(before_dawn.get("minute", 0)) + 40
	check(journal.write("world", {"minute": after_dawn_minute}),
		"persist the post-dawn catch-up minute")
	var dawn_return := _lights_for_saved_minute(int(journal.read("world").get("minute", 0)))
	check(not dawn_return.visible and _lights_are_dark(dawn_return),
		"catch-up across dawn leaves fireflies absent during daylight")
	dawn_return.free()

func _lights_for_saved_minute(minute: int) -> FIREFLY_LIGHTS:
	var lights: FIREFLY_LIGHTS = FIREFLY_LIGHTS.new()
	root.add_child(lights)
	lights.set_world_minute(minute)
	return lights

func _lights_are_dark(lights: FIREFLY_LIGHTS) -> bool:
	for firefly in lights.fireflies:
		if not is_zero_approx(firefly.light.energy):
			return false
	return true

func _lights_are_on(lights: FIREFLY_LIGHTS) -> bool:
	for firefly in lights.fireflies:
		if firefly.light.energy <= 0.0:
			return false
	return true

func _lights_are_within_budgets(lights: FIREFLY_LIGHTS) -> bool:
	for firefly in lights.fireflies:
		var maximum := FIREFLY_LIGHTS.SHADOW_LIGHT_ENERGY \
			if firefly.light.shadow_enabled else FIREFLY_LIGHTS.LIGHT_ENERGY
		if firefly.light.energy > maximum:
			return false
	return true

func _shadowed_light_indices(lights: FIREFLY_LIGHTS) -> Array[int]:
	var indices: Array[int] = []
	for index in lights.fireflies.size():
		if lights.fireflies[index].light.shadow_enabled:
			indices.append(index)
	return indices

func _matches_nearest_shadow_lights(lights: FIREFLY_LIGHTS, center: Vector2) -> bool:
	var first_index := -1
	var second_index := -1
	var first_distance := INF
	var second_distance := INF
	for index in lights.fireflies.size():
		var distance := lights.fireflies[index].light.global_position.distance_squared_to(center)
		if distance < first_distance:
			second_index = first_index
			second_distance = first_distance
			first_index = index
			first_distance = distance
		elif distance < second_distance:
			second_index = index
			second_distance = distance
	var selected := _shadowed_light_indices(lights)
	return selected.size() == FIREFLY_LIGHTS.SHADOW_LIGHT_COUNT \
		and selected.has(first_index) and selected.has(second_index)

func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failed += 1
		push_error("FAIL " + label)
