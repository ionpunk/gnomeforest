extends SceneTree

const GLADE := preload("res://glade.tscn")

var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var directory := OS.get_user_data_dir().path_join("thinking-style-smoke")
	DirAccess.make_dir_recursive_absolute(directory)
	var glade := GLADE.instantiate()
	glade.settings_file.directory = directory
	root.add_child(glade)
	glade.world.set_process(false)
	await process_frame
	check(int(GladeBrain.DEFAULTS.thinking_style) == 0, "residents think one at a time by default")
	check(glade.settings_panel.thinking_style_field != null, "settings offer a thinking style")
	glade.world.minute = 12 * 60
	glade._apply_thinking_style()
	check(glade.world.inference_batch_limit == 1, "sequential style asks for one resident per request")
	var context: Array[Dictionary] = glade.world.perception(false, true)
	check(context.size() == 1, "a sequential request carries a single resident")
	var first := str(context[0].id) if not context.is_empty() else ""
	var second_context: Array[Dictionary] = glade.world.perception(false, true)
	check(not second_context.is_empty() and str(second_context[0].id) != first,
		"the next sequential request moves on to the next waiting resident")
	glade.brain.configure({"mode": 0, "thinking_style": 1}, "")
	glade._apply_thinking_style()
	check(glade.world.inference_batch_limit == GladeWorld.MAX_INFERENCE_BATCH,
		"parallel style batches residents together")
	check(glade.world.perception(false, true).size() > 1, "a parallel request carries several residents")
	glade.queue_free()
	await process_frame
	for file in DirAccess.get_files_at(directory):
		DirAccess.remove_absolute(directory.path_join(file))
	DirAccess.remove_absolute(directory)
	print("Thinking style smoke: %d failed" % failures)
	quit(1 if failures > 0 else 0)

func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failures += 1
		push_error("FAIL " + label)
