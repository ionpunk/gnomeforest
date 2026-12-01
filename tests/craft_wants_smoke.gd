extends SceneTree

# Fen's frog bigger than his hat and Pebble's warm stone come out of their own crafts: a measured
# frog's size is fixed by when and which frog it is, and a stone found on a clear summer afternoon
# is warm. Each want is recorded as met once and saved.

const WORLD := preload("res://scripts/world.gd")

var failed := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	await process_frame
	var directory := "user://craft-wants-%d-%d" % [int(Time.get_unix_time_from_system() * 1000.0), randi()]
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var world: GladeWorld = WORLD.new()
	root.add_child(world)
	world.open_world(directory, false)
	var fen := _actor(world, "fen")
	var pebble := _actor(world, "pebble")
	for actor: GladeResident in [fen, pebble]:
		actor.hunger = 10.0

	# Sizes are deterministic and only some beat the hat.
	check(WORLD.frog_size(1000, 3) == WORLD.frog_size(1000, 3), "a frog's size is fixed")
	var big_minute := -1
	for m in range(0, 20 * 1440, 10):
		if world.frog_beats_hat(m, 1):
			big_minute = m
			break
	check(big_minute >= 0, "some spring or summer frog beats the hat")
	var winter := 3 * 28 * 1440 + 600
	var any_winter := false
	for m in range(winter, winter + 1440 * 5, 10):
		any_winter = any_winter or world.frog_beats_hat(m, 1)
	check(not any_winter, "no giant frogs in winter")

	world.minute = big_minute
	fen.spot = WORLD.LANDMARKS.brook
	fen.trail.clear()
	fen.intent = "tally_frogs"
	world._arrive(fen)
	check(world.wants_met.has("fen.big_frog"), "Fen's want is met")
	var said := false
	for event: Dictionary in world.events.slice(0, 3):
		said = said or str(event.text).contains("bigger than his hat at last")
	check(said, "recorded")

	# A clear summer afternoon (summer starts on day 28; day 28 is a clear weekday).
	var summer_noon := 28 * 1440 + 13 * 60
	check(world.stone_is_warm(summer_noon), "summer afternoon stones are warm")
	check(not world.stone_is_warm(13 * 60), "spring stones are not")
	check(not world.stone_is_warm(28 * 1440 + 8 * 60), "morning stones are not")
	world.minute = summer_noon
	pebble.spot = WORLD.LANDMARKS.fern
	pebble.trail.clear()
	pebble.intent = "find_stone"
	world._arrive(pebble)
	check(world.wants_met.has("pebble.warm_stone"), "Pebble found his warm stone")

	var fen_context: Dictionary = world.perception(false, false, {"fen": true})[0]
	check(fen_context.has("wants_met") and str(fen_context.wants_met).contains("bigger than his hat"),
		"Fen's context says his wish came true")
	world.persist()
	world.free()
	var reopened: GladeWorld = WORLD.new()
	root.add_child(reopened)
	reopened.open_world(directory, false)
	check(reopened.wants_met.has("fen.big_frog") and reopened.wants_met.has("pebble.warm_stone"), "both stay met after a save")
	reopened.free()
	print("craft_wants_smoke: %d failed" % failed)
	quit(1 if failed > 0 else 0)

func _actor(world: GladeWorld, id: String) -> GladeResident:
	for actor: GladeResident in world.cast:
		if actor.id == id:
			return actor
	return null

func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failed += 1
		push_error("FAIL " + label)
