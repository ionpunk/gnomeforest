extends SceneTree

const WORLD := preload("res://scripts/world.gd")
const ACTION_AUDIO := preload("res://scripts/glade_action_audio.gd")

var failed := 0

func _initialize() -> void:
	await process_frame
	if not await _check_audio():
		failed += 1
	print("Action audio smoke: %d failed" % failed)
	quit(1 if failed > 0 else 0)

func _check_audio() -> bool:
	var directory := "user://action-audio-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var world := WORLD.new()
	root.add_child(world)
	world.open_world(directory)
	world.set_process(false)
	world.terrain.prop_feedback.set_process(false)
	world.terrain.tall_grass.set_process(false)
	var audio := world.get_node("ActionAudio") as ACTION_AUDIO
	check(audio.bus == &"SFX" and audio.flute_player.bus == &"SFX"
		and AudioServer.get_bus_index(&"SFX") >= 0 and audio.max_polyphony == 1
		and audio.flute_player.max_polyphony == 1,
		"the interactive world routes separate single-voice action and flute players through the SFX bus")
	for cue in ACTION_AUDIO.CUES:
		var sample := ACTION_AUDIO._streams[cue]
		var expected_duration := 10.0 if cue == &"flute" else 0.22
		var peak := 0
		for offset in range(0, sample.data.size(), 2):
			peak = maxi(peak, absi(sample.data.decode_s16(offset)))
		check(absf(sample.get_length() - expected_duration) < 0.02 and sample.loop_mode == AudioStreamWAV.LOOP_DISABLED
			and peak > 0 and peak < 16384, "%s has the expected duration, does not loop, and has unclipped PCM" % cue)
	var pip := world.cast[1]
	pip.intent = "graze"
	pip.hunger = 60.0
	world.foods.clover = 0
	world._arrive(pip)
	check(not audio.playing and pip.hunger == 60.0, "a failed forage attempt makes no sound")
	world.foods.clover = 1
	world._arrive(pip)
	check(audio.playing and audio.stream == ACTION_AUDIO._streams[&"clover_nibble"]
		and audio.global_position == world.to_global(pip.spot) and pip.hunger < 60.0,
		"a successful clover meal plays its positional nibble")
	check(not audio.play_cue(&"meal", Vector2.ZERO) and audio.stream == ACTION_AUDIO._streams[&"clover_nibble"],
		"a second sound does not interrupt an active cue")
	audio.stop()
	check(not audio.play_cue(&"meal", Vector2.ZERO), "a short global gap still applies when a cue stops")
	await _wait_milliseconds(ACTION_AUDIO.MIN_CUE_GAP_MS + 60)
	check(not audio.play_cue(&"clover_nibble", Vector2.ZERO), "the same cue has a longer repetition limit")
	var visitor_tree := _prop_spot(world.terrain.prop_feedback, &"tree")
	world.terrain.prop_feedback.interact_at(visitor_tree, &"visitor")
	check(audio.playing and audio.stream == ACTION_AUDIO._streams[&"tree_shake"],
		"visitor tree clicks play the quiet scenery cue")
	await _wait_milliseconds(ACTION_AUDIO.MIN_CUE_GAP_MS + 60)
	var tree_spot := _prop_spot(world.terrain.prop_feedback, &"tree", 1)
	pip.spot = tree_spot
	world.terrain.prop_feedback.step_contacts([pip])
	check(audio.playing and audio.stream == ACTION_AUDIO._streams[&"leaf_rustle"] and audio.global_position.is_equal_approx(tree_spot),
		"resident tree contact routes to the leaf rustle at %s (playing %s at %s)" % [tree_spot, audio.playing, audio.global_position])
	await _wait_milliseconds(ACTION_AUDIO.MIN_CUE_GAP_MS + 60)
	check(not audio.playing, "the action stream finishes as a one shot")
	var mushroom_spot := _prop_spot(world.terrain.prop_feedback, &"mushroom")
	check(world.terrain.prop_feedback.interact_at(mushroom_spot, &"resident"), "find a world mushroom to touch")
	check(audio.playing and audio.stream == ACTION_AUDIO._streams[&"mushroom_tap"],
		"resident mushroom contact routes to the soft tap")
	await _wait_milliseconds(ACTION_AUDIO.MIN_CUE_GAP_MS + 60)
	world._catching_up = true
	world.request_character_sound(&"meal", Vector2.ZERO)
	check(not audio.playing, "offline catch-up does not replay past cues")
	world._catching_up = false
	world.process_mode = Node.PROCESS_MODE_DISABLED
	world.request_character_sound(&"meal", Vector2.ZERO)
	check(not audio.playing, "pausing the grove suppresses new cues")
	world.process_mode = Node.PROCESS_MODE_INHERIT
	world.request_character_sound(&"meal", Vector2.ZERO)
	check(audio.playing and audio.stream == ACTION_AUDIO._streams[&"meal"], "the world can request a cue after resuming")
	await _wait_milliseconds(ACTION_AUDIO.REPEAT_GAP_MS + 60)
	var grass := world.terrain.tall_grass
	var resident: GladeResident = world.cast[0]
	var original_cast: Array[GladeResident] = world.cast.duplicate()
	world.cast.clear()
	world.cast.append(resident)
	var grass_sprite: Sprite2D = grass.patch_sprites[0]
	var trails := world.terrain.get_node("Trails") as TileMapLayer
	var route_cell := Vector2i.ZERO
	for direction: Vector2i in grass.DIRECTIONS:
		if trails.get_cell_source_id(grass.patch_cells[0] + direction) >= 0:
			route_cell = grass.patch_cells[0] + direction
			break
	var route_position := Vector2(route_cell * 32) + Vector2(16, 16)
	resident.position = route_position + Vector2(-80, 0)
	grass._process(0.4)
	resident.position = route_position
	grass._process(0.016)
	check(audio.playing and audio.stream == ACTION_AUDIO._streams[&"leaf_rustle"]
		and audio.global_position.is_equal_approx(grass_sprite.global_position),
		"a resident brushing tall grass plays one positional rustle")
	var first_rustle_time: int = audio._last_cue_ms[&"leaf_rustle"]
	grass._process(0.016)
	check(audio._last_cue_ms[&"leaf_rustle"] == first_rustle_time,
		"a resident staying beside one grass patch does not repeat the cue every frame")
	world.cast.assign(original_cast)
	world.free()
	return true

func _wait_milliseconds(duration: int) -> void:
	var deadline := Time.get_ticks_msec() + duration
	while Time.get_ticks_msec() < deadline:
		await process_frame

func _prop_spot(feedback: GladePropFeedback, kind: StringName, occurrence := 0) -> Vector2:
	for prop in feedback.props:
		if prop.kind == kind:
			if occurrence == 0:
				return (prop.pivot as Node2D).global_position
			occurrence -= 1
	return Vector2.INF

func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failed += 1
		push_error("FAIL " + label)
