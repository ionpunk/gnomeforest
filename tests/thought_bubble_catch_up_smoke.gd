extends SceneTree

var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	await process_frame
	var directory := "user://thought-bubble-%s" % Time.get_ticks_usec()
	DirAccess.make_dir_absolute(directory)
	var world := GladeWorld.new()
	root.add_child(world)
	world.open_world(directory, false)
	var resident: GladeResident = world.cast[0]
	resident.add_thought("A fresh thought appears.", true)
	check(resident.thought_bubble.visible, "a displayed inference thought opens its bubble")
	resident.add_thought("A catch-up thought is stored.", false)
	check(resident.thought == "A catch-up thought is stored."
		and resident.thought_history.front() == resident.thought,
		"a catch-up thought becomes current and heads recent history")
	check(not resident.thought_bubble.visible and resident._thought_bubble_remaining == 0.0,
		"a catch-up thought clears the older visible bubble and its timer")
	world.free()
	print("Thought bubble catch-up smoke: %d failed" % failures)
	quit(0 if failures == 0 else 1)

func check(condition: bool, description: String) -> void:
	if condition:
		print("PASS ", description)
	else:
		failures += 1
		push_error("FAIL " + description)
