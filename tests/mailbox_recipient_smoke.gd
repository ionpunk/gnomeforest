extends SceneTree

const WORLD := preload("res://scripts/world.gd")
const GLADE := preload("res://glade.tscn")

var failed := 0

func _initialize() -> void:
	await process_frame
	var directory := "user://mailbox-recipient-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var world: GladeWorld = WORLD.new()
	root.add_child(world)
	world.open_world(directory, false)
	var alder: GladeResident = world._conversation_resident("alder")
	var grum: GladeResident = world._conversation_resident("grum")
	var pip: GladeResident = world._conversation_resident("pip")
	check(world.note_recipients().has(alder) and world.note_recipients().has(grum) and not world.note_recipients().has(pip),
		"the gnomes can receive letters, animals cannot")
	check(world.leave_note("Grum, the ridge stone is ready.", "grum"), "a letter can be left for Grum")
	check(world.notes.back().to == "grum", "the letter records its recipient")
	check(world._unread_note("grum") >= 0 and world._unread_note("alder") == -1,
		"only Grum has unread mail")
	check(world._can_do(grum, "read") and not world._can_do(alder, "read") and not world._can_do(pip, "read"),
		"only the addressee is offered the read action")
	var contexts := {}
	for context: Dictionary in world.perception(false):
		contexts[str(context.get("id"))] = context
	check(contexts.grum.mailbox.unread_count == 1 and not contexts.alder.has("mailbox"),
		"the mailbox context is per resident")
	grum.spot = GladeWorld.LANDMARKS.post
	grum.intent = "read"
	world._arrive(grum)
	check(world.notes.back().read and str(world.events.front().text).contains("Grum read your note"),
		"Grum reads his own letter and the event names him")
	# Legacy notes without a recipient still belong to Alder.
	world.notes.append({"text": "An old note.", "minute": 0, "read": false})
	check(world._unread_note("alder") >= 0 and world._can_do(alder, "read") and world._unread_note("grum") == -1,
		"a note saved before recipients existed is Alder's")
	# A made-up recipient falls back to Alder.
	check(world.leave_note("To nobody.", "nobody") and world.notes.back().to == "alder", "an unknown recipient falls back to Alder")
	world.free()
	await process_frame

	var viewport := SubViewport.new()
	viewport.size = Vector2i(1200, 760)
	root.add_child(viewport)
	var glade := GLADE.instantiate() as Control
	glade.settings_file.directory = directory
	viewport.add_child(glade)
	await process_frame
	await process_frame
	glade.world._interactive = false
	glade._open_note()
	check(glade.note_recipient.item_count >= 10, "the letter dialog lists the cast villagers (%d)" % glade.note_recipient.item_count)
	var target := -1
	for item_index in glade.note_recipient.item_count:
		if str(glade.note_recipient.get_item_metadata(item_index)) == "hazel":
			target = item_index
	glade.note_recipient.select(target)
	glade._note_recipient_changed(target)
	check(glade.note_recipient_label.text.contains("Hazel") and glade.note_entry.placeholder_text.contains("Hazel"),
		"choosing a recipient updates the prompt")
	glade.note_entry.text = "Come to the stump, Hazel."
	glade._submit_note()
	check(glade.world.notes.back().to == "hazel", "the dialog sends the letter to the chosen resident")
	glade.queue_free()
	viewport.queue_free()
	await process_frame
	for path: String in DirAccess.get_files_at(directory):
		DirAccess.remove_absolute(directory.path_join(path))
	DirAccess.remove_absolute(directory)
	print("Mailbox recipient checks: %d failed" % failed)
	quit(1 if failed > 0 else 0)

func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failed += 1
		push_error("FAIL " + label)
