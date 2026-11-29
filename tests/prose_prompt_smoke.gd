extends SceneTree

const WORLD := preload("res://scripts/world.gd")

var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var directory := "user://prose-prompt-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var world: GladeWorld = WORLD.new()
	root.add_child(world)
	world.open_world(directory, false)
	world.minute = 9 * 60
	var context: Array[Dictionary] = world.perception(false)
	var brain := GladeBrain.new()
	root.add_child(brain)
	check(int(GladeBrain.DEFAULTS.prompt_form) == 0, "the structured form stays the default")
	brain.configure({"mode": 1, "url": "http://127.0.0.1:1/v1/chat/completions", "model": "m"}, "")
	var structured := brain._prompt_context(context, 1)
	check(structured[0].has("world_context") and not structured[0].has("situation"), "structured form keeps world_context")
	brain.configure({"mode": 1, "url": "http://127.0.0.1:1/v1/chat/completions", "model": "m", "prompt_form": 1}, "")
	var prose := brain._prompt_context(context, 1)
	check(prose.size() == context.size() and prose[0].has("situation") and not prose[0].has("world_context"),
		"prose form writes one situation per resident")
	var grum := _entry(prose, "grum")
	check(str(grum.situation).contains("Grum") and str(grum.situation).contains("Ashbark"),
		"the situation names the resident and their home")
	check(grum.offered_actions == _entry(structured, "grum").offered_actions
		and grum.goal_ledger == _entry(structured, "grum").goal_ledger,
		"offered actions and goal ids stay exact beside the prose")
	var structured_size := JSON.stringify(structured).length()
	var prose_size := JSON.stringify(prose).length()
	check(prose_size < structured_size, "prose form is smaller (%d against %d characters)" % [prose_size, structured_size])
	for child in root.get_children():
		child.free()
	for path in DirAccess.get_files_at(directory):
		DirAccess.remove_absolute(directory.path_join(path))
	DirAccess.remove_absolute(directory)
	print("Prose prompt smoke: %d failed" % failures)
	quit(1 if failures > 0 else 0)

func _entry(prompt: Array[Dictionary], id: String) -> Dictionary:
	for entry in prompt:
		if entry.id == id:
			return entry
	return {}

func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failures += 1
		push_error("FAIL " + label)
