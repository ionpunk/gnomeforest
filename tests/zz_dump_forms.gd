extends SceneTree
const WORLD := preload("res://scripts/world.gd")
func _initialize() -> void:
	call_deferred("_run")
func _run() -> void:
	var directory := "user://zz-forms"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var world: GladeWorld = WORLD.new()
	root.add_child(world)
	world.open_world(directory, false)
	world.inference_batch_limit = 99
	var records := []
	var brain := GladeBrain.new()
	root.add_child(brain)
	for hour in [7, 12, 17, 22]:
		world.minute = 3 * world.DAY + hour * 60
		var context: Array[Dictionary] = world.perception(false, true)
		for entry in context:
			var one: Array[Dictionary] = [entry]
			var record := {"resident": entry.id, "hour": hour, "offered": entry.offered_actions,
				"goals": entry.goal_ledger.map(func(g): return g.id)}
			for form in [0, 1]:
				brain.configure({"mode": 1, "url": "http://127.0.0.1:1/v1/chat/completions", "model": "m", "prompt_form": form}, "")
				var system_text: String = GladeBrain.SYSTEM + (GladeBrain.PROSE_NOTE if form == 1 else "") + "\nReturn one entry for every input resident in this order: %s." % entry.id
				record["form%d" % form] = {"system": system_text, "user": JSON.stringify(brain._prompt_context(one, 1))}
			records.append(record)
	var f := FileAccess.open("res://.development/forms_dump.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(records))
	f.close()
	print("DUMPED ", records.size())
	quit(0)
