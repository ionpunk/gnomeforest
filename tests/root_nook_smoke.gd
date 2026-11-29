extends SceneTree

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var directory := "user://root-nook-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_absolute(directory)
	var world := GladeWorld.new()
	root.add_child(world)
	world.open_world(directory, false)

	# The prop feedback layer lifts the nook into the world's y-sorted foreground, moving its
	# origin to the foot line and offsetting the sprite so it still draws at (88, 128).
	var nook := world.get_node("SharedRootNook") as Sprite2D
	_check(nook != null and nook.position + nook.offset == Vector2(88, 128)
		and nook.texture.get_size() == Vector2(64, 64),
		"the native-scale root nook is a visual-only sprite above the den stand")

	for resident_id in ["pip", "bramble"]:
		var actor: GladeResident
		for candidate: GladeResident in world.cast:
			if candidate.id == resident_id:
				actor = candidate
		var index := world.cast.find(actor)
		var destination: Vector2 = GladeWorld.LANDMARKS.den + Vector2(8 * index, 0)
		_check(not world.map_grid.get_point_path(world._cell(actor.spot), world._cell(destination)).is_empty(),
			"%s retains a walkable route to the root den" % actor.label)
		world._choose(actor, "den")
		_check(actor.intent == "den" and actor.goal_activity == "den",
			"%s can still choose to rest under the roots" % actor.label)

	_check(world.persist(), "the residents' den visits save")
	world.free()
	var reopened := GladeWorld.new()
	root.add_child(reopened)
	reopened.open_world(directory, false)
	for resident_id in ["pip", "bramble"]:
		var actor: GladeResident
		for candidate: GladeResident in reopened.cast:
			if candidate.id == resident_id:
				actor = candidate
		_check(actor.intent == "den" and actor.goal_activity == "den",
				"%s's den visit survives save and reopen" % actor.label)

	_check(failures == 0, "root nook smoke checks passed")
	quit(1 if failures > 0 else 0)


func _check(condition: bool, description: String) -> void:
	if condition:
		print("PASS ", description)
	else:
		failures += 1
		push_error("FAIL " + description)
