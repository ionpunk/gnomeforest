extends SceneTree

# Companion pick (Kevin 2026-11-30): after a social choice the chooser is asked who to sit with; the
# options are known neighbours who could come; the world validates the pick and sets the preference.

const GLADE := preload("res://glade.tscn")

var failed := 0

func _initialize() -> void:
	await process_frame
	var directory := "user://companion-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1200, 760)
	root.add_child(viewport)
	var glade := GLADE.instantiate() as Control
	glade.settings_file.directory = directory
	viewport.add_child(glade)
	await process_frame
	await process_frame
	var world: GladeWorld = glade.world
	world._interactive = false
	world.minute = 11 * 60
	var hazel: GladeResident = world._conversation_resident("hazel")
	for actor in world.cast:
		actor.intent = ""
		actor.until = 0
		actor.trail.clear()
		actor.hunger = 10.0
	var options := world.companion_options(hazel)
	var ids: Array = options.map(func(o: Dictionary) -> String: return str(o.id))
	check(options.size() >= 2 and ids.has("tobias") and not ids.has("hazel") and not ids.has("ripple"),
		"Hazel's companion options are neighbours she knows (%s)" % str(ids))
	check(not world.apply_companion_choice("hazel", "tobias"), "no companion is set unless she is going to socialise")
	world._choose(hazel, "social")
	check(world.apply_companion_choice("hazel", "tobias") and hazel.preferred_companion_id == "tobias",
		"a valid pick sets her preferred companion")
	check(not world.apply_companion_choice("hazel", "grum_not_a_resident") and hazel.preferred_companion_id == "tobias",
		"an invented pick is refused")
	hazel.preferred_companion_id = ""
	glade.companion_requests["hazel"] = true
	glade._on_chooser_decided("hazel", {"ok": true, "chosen_id": "tobias", "options": options})
	check(hazel.preferred_companion_id == "tobias" and not glade.companion_requests.has("hazel"),
		"the game applies the chooser's companion answer")
	glade.queue_free()
	viewport.queue_free()
	await process_frame
	print("Companion pick smoke: %d failed" % failed)
	quit(1 if failed > 0 else 0)

func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failed += 1
		push_error("FAIL " + label)
