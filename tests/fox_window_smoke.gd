extends SceneTree

# Juni's want: for Rowan to come to the window. Rowan may nose around the Cobblestitch house in the
# evening, once a night; Juni sees him if she is at home and awake, and the first time is her want met.

const WORLD := preload("res://scripts/world.gd")

var failed := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	await process_frame
	var directory := "user://fox-window-%d-%d" % [int(Time.get_unix_time_from_system() * 1000.0), randi()]
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var world: GladeWorld = WORLD.new()
	root.add_child(world)
	world.open_world(directory, false)
	var rowan := _actor(world, "rowan")
	var juni := _actor(world, "juni")
	var wolfy := _actor(world, "wolfy")
	for actor: GladeResident in [rowan, juni]:
		actor.hunger = 10.0
		actor.intent = ""
		actor.until = 0

	world.minute = 12 * 60
	check(not world._can_do(rowan, "visit_window"), "not by day")
	world.minute = 20 * 60
	check(world._can_do(rowan, "visit_window"), "Rowan may come in the evening")
	check(wolfy == null or not world._can_do(wolfy, "visit_window"), "only Rowan")
	check(not world._route_for_action(rowan, "visit_window").is_empty(), "there is a way there")

	juni.spot = WORLD.LANDMARKS.cobblestitch_door
	juni.trail.clear()
	rowan.spot = WORLD.LANDMARKS.cobblestitch_door
	rowan.trail.clear()
	rowan.intent = "visit_window"
	world._arrive(rowan)
	check(world.window_seen == 1 and str(world.events[0].text).contains("Juni was there to see him"),
		"Juni sees him (%s)" % str(world.events[0].text))
	check(not world._can_do(rowan, "visit_window"), "once a night")
	world.persist()
	world.free()
	var reopened: GladeWorld = WORLD.new()
	root.add_child(reopened)
	reopened.open_world(directory, false)
	check(reopened.window_seen == 1, "the sighting is saved")
	reopened.free()
	print("fox_window_smoke: %d failed" % failed)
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
