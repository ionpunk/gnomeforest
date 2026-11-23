extends SceneTree

const WORLD := preload("res://scripts/world.gd")
const ACTION_AUDIO := preload("res://scripts/glade_action_audio.gd")

var failed := 0

func _initialize() -> void:
	await process_frame
	await _check_performance()
	print("Flute performance checks: %d failed" % failed)
	quit(1 if failed > 0 else 0)

func _check_performance() -> void:
	var directory := ProjectSettings.globalize_path("res://.development/flute-performance-%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(directory)
	var world := WORLD.new()
	root.add_child(world)
	world.open_world(directory, true)
	var himp = world.cast[0]
	var day := 1
	world.minute = day * WORLD.DAY + 16 * 60 + 12
	himp.hunger = 20.0
	check(world._can_do(himp, "flute") and world._routine(himp) == "flute",
		"Himp’s rested afternoon routine chooses the scheduled flute performance")
	check(not world._can_do(world.cast[1], "flute"), "other residents are never eligible for Himp’s flute action")
	himp.hunger = 40.0
	check(not world._can_do(himp, "flute"), "a hungry Himp skips leisure")
	himp.hunger = 20.0
	world.minute = 2 * WORLD.DAY + 16 * 60 + 12
	check(not world._can_do(himp, "flute"), "the performance only occurs every third simulation day")
	world.minute = day * WORLD.DAY + 16 * 60 + 12
	world._choose(himp, "flute")
	check(himp.intent == "flute" and himp.goal_target == "stump" and not himp.trail.is_empty(),
		"the performance routes Himp along a reachable path to the meeting stump")
	himp.spot = WORLD.LANDMARKS.stump
	himp.position = himp.spot
	himp.trail.clear()
	himp.intent = "flute"
	world._arrive(himp)
	var audio := world.get_node("ActionAudio") as ACTION_AUDIO
	var flute_player := audio.flute_player
	check(world.activity(himp) == WORLD.ACTIONS.flute[1],
		"the completed performance has a readable authored activity")
	check(flute_player.playing and flute_player.stream == ACTION_AUDIO._streams[&"flute"]
		and flute_player.global_position == world.to_global(himp.spot),
		"arrival plays the positional procedural flute cue")
	var flute: AudioStreamWAV = ACTION_AUDIO._streams[&"flute"]
	var peak := 0
	for offset in range(0, flute.data.size(), 2):
		peak = maxi(peak, absi(flute.data.decode_s16(offset)))
	check(absf(flute.get_length() - 10.0) < 0.01 and peak > 0 and peak < 16384,
		"the generated flute song is exactly ten seconds with unclipped PCM")
	await _wait_milliseconds(ACTION_AUDIO.MIN_CUE_GAP_MS + 60)
	check(not audio.play_cue(&"flute", world.to_global(himp.spot)) and flute_player.playing,
		"a repeated flute request cannot overlap its current song")
	check(audio.play_cue(&"clover_nibble", world.to_global(himp.spot))
		and audio.playing and flute_player.playing,
		"a short SFX plays during the flute without cutting off the song")
	check(world.last_flute_day == day and not world._can_do(himp, "flute"),
		"a performance marks Himp’s one-per-schedule-day record")
	check(world.persist(), "save Himp’s performance day")
	audio.stop()
	flute_player.stop()
	world.minute = 4 * WORLD.DAY + 16 * 60 + 12
	check(world._can_do(himp, "flute"), "the next scheduled performance becomes eligible three days later")
	world._catching_up = true
	world.last_flute_day = day
	himp.intent = "flute"
	himp.trail.clear()
	world._arrive(himp)
	world._catching_up = false
	check(not audio.playing and not flute_player.playing and world.last_flute_day == 4,
		"offline catch-up records the authored event without replaying its sound")
	check(world.persist(), "save the catch-up performance record")
	world.free()
	var reopened := WORLD.new()
	root.add_child(reopened)
	reopened.open_world(directory, false)
	check(reopened.last_flute_day == 4 and not reopened._can_do(reopened.cast[0], "flute"),
		"save and reopen preserve the once-per-day performance guard")
	reopened.free()
	for path_name in DirAccess.get_files_at(directory):
		DirAccess.remove_absolute(directory.path_join(path_name))
	DirAccess.remove_absolute(directory)

func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failed += 1
		push_error("FAIL " + label)

func _wait_milliseconds(duration: int) -> void:
	var deadline := Time.get_ticks_msec() + duration
	while Time.get_ticks_msec() < deadline:
		await process_frame
