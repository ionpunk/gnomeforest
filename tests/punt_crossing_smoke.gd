extends SceneTree

# Tobias's want: once the old punt is mended (8 planks) he may pole it across the brook and back,
# once a day by daylight; a villager waiting at the ferry dock rides along.

const WORLD := preload("res://scripts/world.gd")

var failed := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	await process_frame
	var directory := "user://punt-crossing-%d-%d" % [int(Time.get_unix_time_from_system() * 1000.0), randi()]
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var world: GladeWorld = WORLD.new()
	root.add_child(world)
	world.open_world(directory, false)
	world.minute = 10 * 60
	var tobias := _actor(world, "tobias")
	var hazel := _actor(world, "hazel")
	for actor: GladeResident in [tobias, hazel]:
		actor.hunger = 10.0
		actor.intent = ""
		actor.until = 0

	world.villager_crafts["punt_planks"] = 5
	check(not world._can_do(tobias, "pole_the_punt"), "a half-mended punt stays tied up")
	world.villager_crafts["punt_planks"] = 8
	check(world._can_do(tobias, "pole_the_punt"), "the mended punt can be poled")
	check(not world._can_do(hazel, "pole_the_punt"), "only Tobias poles it")
	world.minute = 22 * 60
	check(not world._can_do(tobias, "pole_the_punt"), "not after dark")
	world.minute = 10 * 60

	hazel.spot = WORLD.LANDMARKS.ferry_dock + Vector2(16, 0)
	hazel.trail.clear()
	var bond_before: int = world._bond_score(tobias, hazel)
	tobias.spot = WORLD.LANDMARKS.ferry_dock
	tobias.trail.clear()
	tobias.intent = "pole_the_punt"
	world._arrive(tobias)
	check(str(world.events[0].text).contains("poled the old punt") and str(world.events[0].text).contains("Hazel aboard"),
		"the crossing is recorded with Hazel aboard (%s)" % str(world.events[0].text))
	check(world._bond_score(tobias, hazel) > bond_before, "the ride brings them closer")
	check(not world._can_do(tobias, "pole_the_punt"), "once a day")

	world.persist()
	world.free()
	var reopened: GladeWorld = WORLD.new()
	root.add_child(reopened)
	reopened.open_world(directory, false)
	check(reopened.last_punt_day == 0, "the crossing day is saved (%d)" % reopened.last_punt_day)
	reopened.free()
	print("punt_crossing_smoke: %d failed" % failed)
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
