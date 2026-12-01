extends SceneTree

# Wren's temper when tired: a talk with a very tired Wren eases loneliness less and brings nobody
# closer. Grum at home at dinner time with Pebble far away is a silent dinner table.

const WORLD := preload("res://scripts/world.gd")

var failed := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	await process_frame
	var directory := "user://tired-temper-%d-%d" % [int(Time.get_unix_time_from_system() * 1000.0), randi()]
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var world: GladeWorld = WORLD.new()
	root.add_child(world)
	world.open_world(directory, false)
	world.minute = 10 * 60
	var wren := _actor(world, "wren")
	var hazel := _actor(world, "hazel")
	for actor: GladeResident in [wren, hazel]:
		actor.hunger = 10.0
		actor.intent = ""
		actor.until = 0
	wren.spot = WORLD.LANDMARKS.commons
	hazel.spot = WORLD.LANDMARKS.commons + Vector2(8, 0)

	wren.needs["fatigue"] = 90.0
	var bond: int = world._bond_score(wren, hazel)
	hazel.trail.clear()
	hazel.intent = "talk_wren"
	world._arrive(hazel)
	check(world._bond_score(wren, hazel) == bond, "a tired Wren's talk brings nobody closer")
	check(str(world.events[0].text).contains("tired and short with Hazel"), "recorded (%s)" % str(world.events[0].text))
	wren.needs["fatigue"] = 10.0
	hazel.trail.clear()
	hazel.intent = "talk_wren"
	world._arrive(hazel)
	check(world._bond_score(wren, hazel) > bond, "a rested Wren talks warmly")

	var grum := _actor(world, "grum")
	var pebble := _actor(world, "pebble")
	var home: Vector2 = WORLD.LANDMARKS[VillagerCast.home("grum")]
	grum.spot = home
	pebble.spot = WORLD.LANDMARKS.fern
	world.minute = 19 * 60
	check(world.silent_dinner(grum), "Grum alone at dinner time")
	pebble.spot = home + Vector2(8, 0)
	check(not world.silent_dinner(grum), "with Pebble home the table is not silent")
	world.minute = 13 * 60
	pebble.spot = WORLD.LANDMARKS.fern
	check(not world.silent_dinner(grum), "only at dinner time")
	world.free()
	print("tired_temper_smoke: %d failed" % failed)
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
