extends SceneTree

# Every action has an activity text while walking and while doing it (a live session found the
# walking text crashing for places missing from its name list, such as the pebble pushes).

const WORLD := preload("res://scripts/world.gd")

var failed := 0

func _initialize() -> void:
	await process_frame
	var directory := "user://activity-text-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var world: GladeWorld = WORLD.new()
	root.add_child(world)
	world.open_world(directory, false)
	var all_ok := true
	for actor in world.cast:
		if actor is WORLD.POND_FISH:
			continue
		for action: String in WORLD.ACTIONS:
			actor.intent = action
			actor.until = world.minute + 30
			actor.trail.assign([actor.spot + Vector2(8, 0)])
			var walking := world.activity(actor)
			actor.trail.clear()
			var doing := world.activity(actor)
			if walking.is_empty() or doing.is_empty():
				all_ok = false
				print("empty activity: ", actor.id, " ", action)
	check(all_ok, "every action has walking and doing text for every resident")
	world.free()
	print("Activity text smoke: %d failed" % failed)
	quit(1 if failed > 0 else 0)

func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failed += 1
		push_error("FAIL " + label)
