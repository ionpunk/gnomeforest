extends SceneTree

const WORLD := preload("res://scripts/world.gd")
const TERRAIN := preload("res://scripts/glade_terrain.gd")
const BRAIN := preload("res://scripts/brain.gd")
const FISH := preload("res://scripts/pond_fish.gd")
const GLADE := preload("res://glade.tscn")

var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	await process_frame
	_use_cached_ground_test_textures()
	var directory := "user://wanderlust-smoke-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var world: GladeWorld = WORLD.new()
	root.add_child(world)
	world.open_world(directory, false)
	world.inference_batch_limit = 99  # these checks follow one resident through repeated requests
	_check_rates_and_rain(world)
	_check_model_gate(world)
	await _check_ui(world, directory)
	_check_seeded_destination(world)
	await _check_trip_return_and_blocked_route(world)
	await _check_save_catch_up_and_legacy(world, directory)
	await process_frame
	_cleanup(directory)
	print("Wanderlust checks: %d failed" % failures)
	quit(1 if failures > 0 else 0)

func _use_cached_ground_test_textures() -> void:
	var image := Image.create_empty(1, 1, false, Image.FORMAT_RGBA8)
	var texture := ImageTexture.create_from_image(image)
	TERRAIN._deep_forest_ground_texture = texture
	TERRAIN._berry_thicket_ground_texture = texture
	TERRAIN._rocky_ridge_ground_texture = texture
	TERRAIN._moonlit_clearing_ground_texture = texture

func _check_rates_and_rain(world: GladeWorld) -> void:
	var wolf := _actor(world, "wolfy")
	var hedgehog := _actor(world, "bramble")
	var default_resident := _actor(world, "pip")
	var unknown := GladeResident.new()
	unknown.species = "unknown species"
	check(is_equal_approx(world.wanderlust_multiplier(wolf), 1.3)
		and is_equal_approx(world.wanderlust_multiplier(hedgehog), 0.8)
		and is_equal_approx(world.wanderlust_multiplier(default_resident), 1.0)
		and is_equal_approx(world.wanderlust_multiplier(unknown), 1.0),
		"wolf, hedgehog, known-other, and unknown species use explicit trait multipliers")
	unknown.free()
	var threshold_days := WORLD.WANDERLUST_THRESHOLD / float(WORLD.DAY)
	var wolf_days := threshold_days / world.wanderlust_multiplier(wolf)
	var hedgehog_days := threshold_days / world.wanderlust_multiplier(hedgehog)
	check(threshold_days >= 6.0 and threshold_days <= 7.0 and wolf_days >= 5.0
		and wolf_days <= 5.1 and hedgehog_days >= 8.0 and hedgehog_days <= 8.2,
		"normal wanderlust thresholds scale to about 5 days for wolves and 8 for hedgehogs")
	var baseline := _actor(world, "hazel")
	baseline.wanderlust_progress = 0.0
	world.weather_cycle.set_manual_weather(WORLD.WEATHER_CYCLE.WeatherType.CLEAR)
	world._advance_wanderlust(baseline)
	var clear_increment := baseline.wanderlust_progress
	baseline.wanderlust_progress = 0.0
	world.weather_cycle.set_manual_weather(WORLD.WEATHER_CYCLE.WeatherType.DRIZZLE)
	world._advance_wanderlust(baseline)
	check(is_equal_approx(clear_increment, 1.0)
		and is_equal_approx(baseline.wanderlust_progress, clear_increment * WORLD.WANDERLUST_RAIN_RATE),
		"drizzle accumulates wanderlust at half the clear-weather rate")
	world.weather_cycle.resume_natural_weather(world.minute)

func _check_model_gate(world: GladeWorld) -> void:
	var himp := _actor(world, "hazel")
	world.minute = 9 * 60
	world.inference_available = false
	himp.wanderlust_progress = WORLD.WANDERLUST_THRESHOLD - 1.0
	world.advance()
	check(himp.wanderlust_phase.is_empty() and himp.wanderlust_trips == 0,
		"reaching the threshold never starts an authored trip without a model choice")
	himp.wanderlust_progress = WORLD.WANDERLUST_THRESHOLD
	var context := _resident_context(world.perception(true, true), "hazel")
	var actions: Array = context.get("offered_actions", [])
	check(actions.has("explore") and context.get("wanderlust", {}).get("status") == "ready",
		"the inference request offers explore only after the meter is ready")
	var brain := BRAIN.new()
	var prompt: Array[Dictionary] = brain._prompt_context([context], 1)
	check(prompt[0].world_context.wanderlust.trait_multiplier == 1.0,
		"the local-model prompt includes the resident's current wanderlust status and trait")
	brain.free()
	world.apply_thoughts({"hazel": {"thought": "I will keep watching the woods.", "action": null}},
		{"hazel": actions})
	check(himp.wanderlust_phase.is_empty() and himp.wanderlust_trips == 0,
		"a wait response at threshold does not fabricate an exploration decision")
	world.inference_available = true

func _check_ui(world: GladeWorld, directory: String) -> void:
	var glade: Control = GLADE.instantiate()
	var settings: GladeJournal = glade.get("settings_file")
	settings.directory = directory.path_join("traits-ui")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(settings.directory))
	root.add_child(glade)
	await process_frame
	var ui_world: GladeWorld = glade.get("world")
	ui_world._interactive = false
	glade.call("_open_resident", _cast_index(ui_world, "pip"))
	var attributes: Dictionary = glade.get("resident_attributes")
	check(attributes["Wanderlust"].text == "1.0×",
		"the character traits UI shows the explicit default multiplier")
	glade.call("_open_resident", _cast_index(ui_world, "bramble"))
	check(attributes["Wanderlust"].text == "0.8×",
		"the character traits UI shows Bramble's hedgehog multiplier")
	glade.call("_open_resident", _cast_index(ui_world, "wolfy"))
	check(attributes["Wanderlust"].text == "1.3×",
		"the character traits UI shows Wolfy's wolf multiplier")
	glade.queue_free()
	await process_frame

func _check_seeded_destination(world: GladeWorld) -> void:
	var himp := _actor(world, "hazel")
	world.wanderlust_seed = 200
	himp.wanderlust_trips = 0
	var first: Variant = world._choose_wanderlust_destination(himp)
	var second: Variant = world._choose_wanderlust_destination(himp)
	var selected_seed := world.wanderlust_seed
	while first is Vector2 and world.map_grid.get_point_path(world._cell(himp.spot),
			world._cell(first)).is_empty() and selected_seed < 400:
		selected_seed += 1
		world.wanderlust_seed = selected_seed
		first = world._choose_wanderlust_destination(himp)
	second = world._choose_wanderlust_destination(himp)
	check(first is Vector2 and first == second and not world.map_grid.is_point_solid(world._cell(first))
		and first.distance_to(world._wanderlust_home_position(himp)) >= WORLD.WANDERLUST_MIN_DISTANCE,
		"a fixed seed selects a reproducible valid destination at least 20 tiles from home")
	check(not world.map_grid.get_point_path(world._cell(himp.spot), world._cell(first)).is_empty(),
		"the selected test destination has an authoritative route for the arrival scenario")

func _check_trip_return_and_blocked_route(world: GladeWorld) -> void:
	var himp := _actor(world, "hazel")
	var home := world._wanderlust_home_position(himp)
	world.minute = 9 * 60
	world.wanderlust_seed = 200
	himp.wanderlust_trips = 0
	var destination: Variant = world._choose_wanderlust_destination(himp)
	var seed_limit := 400
	while destination is Vector2 and world.map_grid.get_point_path(world._cell(home),
			world._cell(destination)).is_empty() and world.wanderlust_seed < seed_limit:
		world.wanderlust_seed += 1
		destination = world._choose_wanderlust_destination(himp)
	himp.wanderlust_progress = WORLD.WANDERLUST_THRESHOLD
	var request := _resident_context(world.perception(true, true), "hazel")
	var offered: Array = request.get("offered_actions", [])
	check(offered.has("explore"), "the threshold-ready explore action is available to the model")
	world.apply_thoughts({"hazel": {"thought": "The distant woods sound interesting.",
		"action": "explore"}}, {"hazel": offered})
	check(himp.wanderlust_phase == WORLD.WANDERLUST_OUTBOUND and himp.wanderlust_trips == 1,
		"an accepted model proposal starts exactly one trip and routes it through the map grid")
	var arrived := false
	for _tick in 6000:
		if himp.wanderlust_phase == WORLD.WANDERLUST_STAYING:
			arrived = true
			break
		world.advance()
	check(arrived and world._cell(himp.spot) == world._cell(himp.wanderlust_destination),
		"the resident arrives at the selected distant destination before staying")
	var stay_started := world.minute
	var expected_stay_end := stay_started + WORLD.WANDERLUST_EXPLORATION_MINUTES
	check(himp.wanderlust_stay_until == expected_stay_end,
		"arrival starts a stay lasting exactly one simulation day")
	world.minute = expected_stay_end - 1
	world._advance_wanderlust(himp)
	check(himp.wanderlust_phase == WORLD.WANDERLUST_STAYING,
		"the resident remains at the destination until the full day has elapsed")
	world.minute = expected_stay_end
	world._advance_wanderlust(himp)
	check(himp.wanderlust_phase == WORLD.WANDERLUST_RETURNING,
		"the resident begins the home route when the one-day stay ends")
	for _tick in 6000:
		if himp.wanderlust_phase.is_empty():
			break
		world.advance()
	check(himp.wanderlust_phase.is_empty() and world._cell(himp.spot) == world._cell(home)
			and himp.wanderlust_trips == 1,
		"the completed trip returns home without starting a second trip")

	world.wanderlust_seed += 31
	var blocked: Variant = world._choose_wanderlust_destination(himp)
	if not blocked is Vector2:
		check(false, "a valid map candidate exists for blocked-route coverage")
		return
	var blocked_cell := world._cell(blocked)
	himp.spot = WORLD.LANDMARKS.lookout
	himp.position = himp.spot
	himp.trail.clear()
	himp.until = world.minute
	himp.wanderlust_progress = WORLD.WANDERLUST_THRESHOLD
	world.map_grid.set_point_solid(blocked_cell, true)
	var attempts_before := himp.wanderlust_trips
	var started := world._start_wanderlust_trip(himp, blocked)
	world.map_grid.set_point_solid(blocked_cell, false)
	check(started and himp.wanderlust_trips == attempts_before + 1
		and himp.wanderlust_phase == WORLD.WANDERLUST_RETURNING
		and himp.last_action_result.contains("blocked"),
		"a blocked pathfinder attempt is recorded and immediately routes the resident home")
	for _tick in 6000:
		if himp.wanderlust_phase.is_empty():
			break
		world.advance()
	check(himp.wanderlust_phase.is_empty() and world._cell(himp.spot) == world._cell(home),
		"a blocked exploration attempt resolves by returning to the resident's home")

	world.minute = (int(world.minute / WORLD.DAY) + 1) * WORLD.DAY + 9 * 60
	himp.wanderlust_progress = WORLD.WANDERLUST_THRESHOLD
	himp.until = world.minute
	var next_request := _resident_context(world.perception(true, true), "hazel")
	var next_actions: Array = next_request.get("offered_actions", [])
	world.apply_thoughts({"hazel": {"thought": "I would like to explore farther today.",
		"action": "explore"}}, {"hazel": next_actions})
	var interrupted_arrival := false
	for _tick in 6000:
		if himp.wanderlust_phase == WORLD.WANDERLUST_STAYING:
			interrupted_arrival = true
			break
		world.advance()
	if interrupted_arrival:
		himp.until = world.minute
		var interruption_request := _resident_context(world.perception(true, true), "hazel")
		var interruption_actions: Array = interruption_request.get("offered_actions", [])
		var interruption_action := ""
		for action: String in interruption_actions:
			if action != "explore" and world._can_do(himp, action) \
					and world._has_action_route(himp, action):
				interruption_action = action
				break
		var accepted := false
		if not interruption_action.is_empty():
			world.apply_thoughts({"hazel": {"thought": "I have another useful thing to do.",
				"action": interruption_action}}, {"hazel": interruption_actions})
			accepted = himp.wanderlust_phase == WORLD.WANDERLUST_RETURN_AFTER_ACTION
		for _tick in 6000:
			if himp.wanderlust_phase.is_empty():
				break
			world.advance()
		check(accepted and himp.wanderlust_phase.is_empty()
			and world._cell(himp.spot) == world._cell(home),
			"a validated model action interrupts the stay, then the resident returns home")
	else:
		check(false, "a second accepted trip reaches its destination for interruption coverage")

func _check_save_catch_up_and_legacy(world: GladeWorld, directory: String) -> void:
	var pip := _actor(world, "pip")
	var home := world._wanderlust_home_position(pip)
	var destination: Variant = world._choose_wanderlust_destination(pip)
	if not destination is Vector2:
		check(false, "a valid destination exists for save and catch-up coverage")
		return
	pip.spot = destination
	pip.position = destination
	pip.wanderlust_progress = 456.5
	pip.wanderlust_trips = 3
	pip.wanderlust_phase = WORLD.WANDERLUST_STAYING
	pip.wanderlust_destination = destination
	pip.wanderlust_stay_until = world.minute + 10
	pip.intent = "explore"
	pip.goal_activity = "Exploring a distant part of the forest"
	pip.until = world.minute + 10
	world.wanderlust_seed = 8675309
	var saved_minute := world.minute
	var expected_stay_until := pip.wanderlust_stay_until
	check(world.persist(), "active wanderlust and the fixed world seed save")
	var journal := GladeJournal.new()
	journal.directory = directory
	var saved := journal.read("world")
	saved.saved_at = Time.get_unix_time_from_system() + 3600.0
	check(journal.write("world", saved), "prepare an immediate save and reopen")
	world.free()
	var reopened: GladeWorld = WORLD.new()
	root.add_child(reopened)
	reopened.open_world(directory, false)
	var restored_pip := _actor(reopened, "pip")
	check(reopened.minute == saved_minute and reopened.wanderlust_seed == 8675309
		and is_equal_approx(restored_pip.wanderlust_progress, 456.5)
		and restored_pip.wanderlust_phase == WORLD.WANDERLUST_STAYING
		and restored_pip.wanderlust_destination == destination
		and restored_pip.wanderlust_stay_until == expected_stay_until,
		"immediate reopen restores the timer, destination, and exact stay deadline")
	var away_save := journal.read("world")
	away_save.saved_at = Time.get_unix_time_from_system() - (WORLD.DAY + 120) * WORLD.STEP
	check(journal.write("world", away_save), "prepare more than one day of simulated-away time")
	reopened.free()
	var caught_up: GladeWorld = WORLD.new()
	root.add_child(caught_up)
	caught_up.open_world(directory, false)
	restored_pip = _actor(caught_up, "pip")
	check(caught_up.minute == saved_minute + WORLD.DAY and caught_up.wanderlust_seed == 8675309,
		"reopening bounds catch-up to one day and preserves the trip seed")
	check(restored_pip.wanderlust_trips == 3 and restored_pip.wanderlust_progress > 456.5
		and (restored_pip.wanderlust_phase == WORLD.WANDERLUST_RETURNING
			or restored_pip.wanderlust_phase.is_empty()),
		"save and bounded catch-up preserve the active trip without duplicating it")
	check(restored_pip.wanderlust_phase.is_empty() or restored_pip.intent == "return_home",
		"catch-up resolves the expired stay into the authoritative home route")
	world = caught_up
	var legacy := journal.read("world")
	legacy.erase("wanderlust_seed")
	for actor_id: String in legacy.get("actors", {}):
		var actor_state: Dictionary = legacy.actors[actor_id]
		for key in ["wanderlust_progress", "wanderlust_phase", "wanderlust_destination_x",
				"wanderlust_destination_y", "wanderlust_stay_until", "wanderlust_trips"]:
			actor_state.erase(key)
		legacy.actors[actor_id] = actor_state
	legacy.saved_at = Time.get_unix_time_from_system() + 3600.0
	check(journal.write("world", legacy), "write a legacy save without wanderlust fields")
	world.free()
	var old_save: GladeWorld = WORLD.new()
	root.add_child(old_save)
	old_save.open_world(directory, false)
	var legacy_defaults := true
	for actor: GladeResident in old_save.cast:
		if actor is FISH:
			continue
		legacy_defaults = legacy_defaults and actor.wanderlust_progress == 0.0 \
			and actor.wanderlust_phase.is_empty() and actor.wanderlust_trips == 0
	check(legacy_defaults, "legacy resident saves default to no active trip and an empty meter")
	var scene_glade: Control = GLADE.instantiate()
	var settings: GladeJournal = scene_glade.get("settings_file")
	settings.directory = directory
	root.add_child(scene_glade)
	await process_frame
	var scene_world: GladeWorld = scene_glade.get("world")
	scene_world._interactive = false
	scene_glade.call("_open_resident", _cast_index(scene_world, "bramble"))
	var old_attributes: Dictionary = scene_glade.get("resident_attributes")
	check(old_attributes["Wanderlust"].text == "0.8×",
		"legacy residents derive their visible multiplier from their species")
	scene_glade.queue_free()
	old_save.free()
	await process_frame

func _cast_index(world: GladeWorld, actor_id: String) -> int:
	for index in world.cast.size():
		if world.cast[index].id == actor_id:
			return index
	return -1

func _actor(world: GladeWorld, actor_id: String) -> GladeResident:
	for actor: GladeResident in world.cast:
		if actor.id == actor_id:
			return actor
	return null

func _resident_context(batch: Array[Dictionary], actor_id: String) -> Dictionary:
	for context: Dictionary in batch:
		if context.get("id") == actor_id:
			return context
	return {}

func _cleanup(directory: String) -> void:
	var traits_ui_directory := directory.path_join("traits-ui")
	if DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(traits_ui_directory)):
		for path in DirAccess.get_files_at(traits_ui_directory):
			DirAccess.remove_absolute(traits_ui_directory.path_join(path))
		DirAccess.remove_absolute(traits_ui_directory)
	for path in DirAccess.get_files_at(directory):
		DirAccess.remove_absolute(directory.path_join(path))
	DirAccess.remove_absolute(directory)

func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failures += 1
		push_error("FAIL " + label)
