extends SceneTree

# The Underhill playground: only the four children may play there, by day; children playing there
# at the same time play together, which grows their bond and eases loneliness.

const WORLD := preload("res://scripts/world.gd")

var failed := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	await process_frame
	var directory := "user://playground-%d-%d" % [int(Time.get_unix_time_from_system() * 1000.0), randi()]
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var world: GladeWorld = WORLD.new()
	root.add_child(world)
	world.open_world(directory, false)
	world.minute = 10 * 60
	var juni := _actor(world, "juni")
	var posy := _actor(world, "posy")
	var wren := _actor(world, "wren")
	for actor: GladeResident in [juni, posy, wren]:
		actor.hunger = 10.0

	check(world._can_do(juni, "play_playground") and world._can_do(posy, "play_playground"),
		"the children may play")
	check(not world._can_do(wren, "play_playground"), "adults are not offered the playground")
	world.minute = 22 * 60
	check(not world._can_do(juni, "play_playground"), "nobody plays there at night")
	world.minute = 10 * 60
	juni.hunger = 80.0
	check(not world._can_do(juni, "play_playground"), "a hungry child does not play")
	juni.hunger = 10.0

	# Alone: a swing and less boredom.
	juni.needs["boredom"] = 60.0
	juni.spot = WORLD.LANDMARKS.playground
	juni.trail.clear()
	juni.intent = "play_playground"
	world._arrive(juni)
	check(float(juni.needs.boredom) <= 30.0, "playing eases boredom (%.1f)" % float(juni.needs.boredom))
	check(str(world.events[0].text).contains("Juni") and str(world.events[0].text).contains("swing"),
		"playing alone is recorded (%s)" % str(world.events[0].text))

	# Together: Posy arrives while Juni is still playing.
	var bond_before: int = world._bond_score(juni, posy)
	posy.needs["social"] = 70.0
	posy.spot = WORLD.LANDMARKS.playground + Vector2(16, 0)
	posy.trail.clear()
	posy.intent = "play_playground"
	world._arrive(posy)
	check(str(world.events[0].text).contains("played together"), "they play together (%s)" % str(world.events[0].text))
	check(world._bond_score(juni, posy) > bond_before, "their bond grows")
	check(float(posy.needs.social) < 70.0, "playing together eases loneliness")
	world.free()
	print("playground_smoke: %d failed" % failed)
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
