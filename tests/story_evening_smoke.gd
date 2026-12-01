extends SceneTree

# Story evenings: after dusk Hazel may tell one story a night at the story ring; while she tells it
# other villagers are offered "hear_story", and those who arrive in time grow their bond with her.

const WORLD := preload("res://scripts/world.gd")

var failed := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	await process_frame
	var directory := "user://story-evening-%d-%d" % [int(Time.get_unix_time_from_system() * 1000.0), randi()]
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var world: GladeWorld = WORLD.new()
	root.add_child(world)
	world.open_world(directory, false)
	var hazel := _actor(world, "hazel")
	var fen := _actor(world, "fen")
	for actor: GladeResident in [hazel, fen]:
		actor.hunger = 10.0
		actor.intent = ""
		actor.until = 0

	world.minute = 12 * 60
	check(not world._can_do(hazel, "tell_story"), "no stories at midday")
	world.minute = 20 * 60 + 30
	check(world._can_do(hazel, "tell_story"), "Hazel may tell a story after dusk")
	check(not world._can_do(fen, "tell_story"), "only Hazel tells the stories")
	check(not world._can_do(fen, "hear_story"), "nothing to hear before she starts")

	# Hazel starts at the ring.
	hazel.spot = WORLD.LANDMARKS.story_ring
	hazel.trail.clear()
	hazel.intent = "tell_story"
	world._arrive(hazel)
	check(str(world.events[0].text).contains("began telling a story"), "the story begins (%s)" % str(world.events[0].text))
	check(not world._can_do(hazel, "tell_story"), "one story a night")
	check(world._story_teller_at_ring() == hazel, "Hazel is telling it")
	check(world._can_do(fen, "hear_story"), "Fen may come and listen")

	# Fen arrives in time.
	var bond_before: int = world._bond_score(fen, hazel)
	fen.needs["social"] = 60.0
	fen.spot = WORLD.LANDMARKS.story_ring + Vector2(16, 8)
	fen.trail.clear()
	fen.intent = "hear_story"
	world._arrive(fen)
	check(str(world.events[0].text).contains("heard Hazel's story"), "Fen hears it (%s)" % str(world.events[0].text))
	check(world._bond_score(fen, hazel) > bond_before, "the bond with Hazel grows")
	check(float(fen.needs.social) < 60.0, "listening eases loneliness")

	# After she finishes there is nothing to hear.
	world.minute = hazel.until + 1
	check(world._story_teller_at_ring() == null, "the story is over once her time is up")

	# The night of the last story survives a save.
	world.persist()
	var night: int = world.story_night
	world.free()
	var reopened: GladeWorld = WORLD.new()
	root.add_child(reopened)
	reopened.open_world(directory, false)
	check(reopened.story_night == night, "the story night is saved")
	reopened.free()
	print("story_evening_smoke: %d failed" % failed)
	quit(1 if failed > 0 else 0)

func _actor(world: GladeWorld, id: String) -> GladeResident:
	for actor: GladeResident in world.cast:
		if actor.id == id:
			return actor
	check(false, "resident %s exists" % id)
	return null

func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failed += 1
		push_error("FAIL " + label)
