extends SceneTree

# Quirks (Kevin 2026-11-30): habits from each villager's bio that supplement the Big Five, labelled
# "Quirks"; they reach both prompt forms and the character details, and animals have none.

const GLADE := preload("res://glade.tscn")

var failed := 0

func _initialize() -> void:
	await process_frame
	var all_have := true
	for id: String in VillagerCast.ids():
		all_have = all_have and VillagerCast.quirks(id).size() >= 2
	check(all_have and VillagerCast.quirks("pip").is_empty(), "every villager has quirks, animals none")
	var directory := "user://quirks-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1200, 760)
	root.add_child(viewport)
	var glade := GLADE.instantiate() as Control
	glade.settings_file.directory = directory
	viewport.add_child(glade)
	await process_frame
	await process_frame
	glade.world._interactive = false
	var context: Dictionary = {}
	for entry: Dictionary in glade.world.perception(false):
		if entry.id == "grum":
			context = entry
	check((context.character.quirks as Array).has("Hums when he works"), "Grum's quirks are in his character context")
	var prose := ContextNarrator.situation({"name": "Grum", "species": "gnome", "quirks": context.character.quirks,
		"personality": context.character.personality}, {})
	check(prose.contains("Quirks: up before light"), "the prose form writes them as Quirks")
	var grum_index := -1
	for i in glade.world.cast.size():
		if glade.world.cast[i].id == "grum":
			grum_index = i
	glade.portrait_buttons[grum_index].pressed.emit()
	await process_frame
	check(glade.quirks_heading.visible and glade.quirks_heading.text == "Quirks"
		and glade.quirks_label.text.contains("Hums when he works"), "the character details list them under Quirks")
	glade.queue_free()
	viewport.queue_free()
	await process_frame
	print("Quirks smoke: %d failed" % failed)
	quit(1 if failed > 0 else 0)

func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failed += 1
		push_error("FAIL " + label)
