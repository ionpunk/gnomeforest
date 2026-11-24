extends SceneTree

const WORLD := preload("res://scripts/world.gd")

var failed := 0

func _initialize() -> void:
	await process_frame
	var directory := "user://visitor-keepsake-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var saved_size: Vector2i = root.size
	var scene: PackedScene = load("res://glade.tscn") as PackedScene
	var glade: Node = scene.instantiate()
	var settings: GladeJournal = glade.get("settings_file") as GladeJournal
	settings.directory = directory
	root.add_child(glade)
	await process_frame
	await process_frame
	glade.call("_set_journal_visible", true)
	await process_frame
	var world: GladeWorld = glade.get("world") as GladeWorld
	var keepsake_button: Button = glade.get("keepsake_button") as Button
	var move_acorn_button: Button = glade.get("move_acorn_button") as Button
	check(not world.has_visitor_acorn and not world.himp_noticed_visitor_acorn,
		"new world starts without an acorn or notice")
	check(not world.terrain.visitor_acorn.visible,
		"the mailbox-adjacent acorn is hidden before the visitor leaves it")
	for size: Vector2i in [Vector2i(1200, 760), Vector2i(1600, 900)]:
		root.size = size
		await process_frame
		await process_frame
		var button_rect: Rect2 = keepsake_button.get_global_rect()
		var panel_rect: Rect2 = (glade.get("journal_panel") as Control).get_global_rect()
		check(keepsake_button.is_visible_in_tree() and panel_rect.encloses(button_rect)
			and Rect2(Vector2.ZERO, Vector2(size)).encloses(button_rect),
			"the keepsake button stays readable inside the journal at %s" % size)
	keepsake_button.pressed.emit()
	check(world.has_visitor_acorn and world.terrain.visitor_acorn.visible
		and world.visitor_acorn_position == GladeWorld.VISITOR_ACORN_DEFAULT_POSITION,
		"the visitor leaves an acorn and it appears beside the mailbox")
	check(keepsake_button.disabled and keepsake_button.text == "Acorn placed"
		and move_acorn_button.visible,
		"the keepsake button prevents repeat placement")
	var event_count: int = world.events.size()
	check(not world.leave_visitor_acorn() and world.events.size() == event_count,
		"a duplicate placement is rejected without another event")
	var original_acorn_position: Vector2 = world.visitor_acorn_position
	move_acorn_button.pressed.emit()
	check(glade.moving_visitor_acorn and move_acorn_button.text == "Cancel move",
		"Move acorn enters map placement mode")
	for invalid_target: Dictionary in [
		{"point": Vector2(344, 184), "label": "water is rejected"},
		{"point": Vector2(240, 96), "label": "a blocked garden tile is rejected"},
		{"point": Vector2(400, 224), "label": "an in-bounds tile beyond the nearby radius is rejected"},
		{"point": Vector2(9999, 9999), "label": "a point outside world bounds is rejected"},
	]:
		_click_map_world_point(glade, invalid_target.point)
		check(world.visitor_acorn_position == original_acorn_position
			and glade.moving_visitor_acorn,
			"%s without leaving move mode" % invalid_target.label)
	var cancel := InputEventKey.new()
	cancel.keycode = KEY_ESCAPE
	cancel.pressed = true
	glade.call("_unhandled_key_input", cancel)
	check(not glade.moving_visitor_acorn and move_acorn_button.text == "Move acorn",
		"Escape cancels move mode without changing the acorn")
	move_acorn_button.pressed.emit()
	var camera_before_drag: Vector2 = glade.camera.position
	var screen_start := _screen_point_for_world(glade, Vector2(208, 224))
	var drag_start := InputEventMouseButton.new()
	drag_start.position = screen_start
	drag_start.button_index = MOUSE_BUTTON_LEFT
	drag_start.pressed = true
	glade.call("_handle_map_pointer", drag_start)
	var drag_motion := InputEventMouseMotion.new()
	drag_motion.position = screen_start + Vector2(20, 12)
	glade.call("_handle_map_pointer", drag_motion)
	var drag_release := InputEventMouseButton.new()
	drag_release.position = drag_motion.position
	drag_release.button_index = MOUSE_BUTTON_LEFT
	glade.call("_handle_map_pointer", drag_release)
	check(glade.camera.position != camera_before_drag
		and world.visitor_acorn_position == original_acorn_position
		and glade.moving_visitor_acorn,
		"camera drag still pans and does not place the acorn")
	_click_map_world_point(glade, Vector2(208, 224))
	check(not glade.moving_visitor_acorn
		and world.visitor_acorn_position == Vector2(208, 224)
		and world.terrain.visitor_acorn.position == world.visitor_acorn_position,
		"a valid click snaps and moves the single acorn")
	check(world.journal.read("world").get("visitor_acorn_x") == 208.0
		and world.journal.read("world").get("visitor_acorn_y") == 224.0,
		"the moved acorn position is saved")
	var saved: Dictionary = world.journal.read("world")
	check(bool(saved.get("has_visitor_acorn", false))
		and not bool(saved.get("himp_noticed_visitor_acorn", true)),
		"the saved world records the item and its unobserved state")

	glade.call("_open_note")
	(glade.get("note_entry") as TextEdit).text = "The oak shade is lovely today."
	(glade.get("note_dialog") as AcceptDialog).confirmed.emit()
	check(world.notes.size() == 1 and not bool(world.notes[0].read),
		"leaving the keepsake preserves the existing unread-note flow")
	var himp: GladeResident = world.cast[0]
	check(world._can_do(himp, "read") and world._routine(himp) != "read",
		"the post remains available to inference without an authored read routine")
	himp.spot = GladeWorld.LANDMARKS.post
	himp.position = himp.spot
	himp.until = world.minute - 1
	var post_request: Dictionary = world.perception(false)[0]
	world.apply_thoughts({"himp": {"thought": "The mailbox has a little surprise.", "action": "read"}},
		{}, {"himp": post_request})
	glade.call("_open_resident", 0)
	(glade.get("resident_tabs") as TabContainer).current_tab = 2
	world._process(GladeWorld.STEP)
	check(world.himp_noticed_visitor_acorn and world.notes[0].read
		and not str(world.notes[0].get("reply", "")).is_empty(),
		"one ordinary post visit notices the acorn and still reads/replies to the note")
	check(GladeWorld.MOVED_VISITOR_ACORN_MEMORY in world.recent_memories(himp),
		"Himp's journal records the factual nearby keepsake memory")
	check((glade.get("memory_text") as Label).text.contains(GladeWorld.MOVED_VISITOR_ACORN_MEMORY),
		"the resident Journal panel refreshes through the ordinary world changed signal")
	check(world.move_visitor_acorn(Vector2(224, 224))
		and GladeWorld.MOVED_VISITOR_ACORN_MEMORY in world.recent_memories(himp),
		"moving the acorn later does not rewrite Himp's earlier location memory")
	check(not world._can_do(himp, "read"), "Himp does not repeatedly revisit an already noticed keepsake")
	check(world.persist(), "save the noticed acorn and note reply")
	glade.call("_refresh")
	glade.queue_free()
	await process_frame

	var reopened: Node = scene.instantiate()
	(reopened.get("settings_file") as GladeJournal).directory = directory
	root.add_child(reopened)
	await process_frame
	await process_frame
	var reopened_world: GladeWorld = reopened.get("world") as GladeWorld
	check(reopened_world.has_visitor_acorn and reopened_world.himp_noticed_visitor_acorn
		and reopened_world.terrain.visitor_acorn.visible
		and reopened_world.visitor_acorn_position == Vector2(224, 224),
		"the visible acorn and Himp's notice survive reopening")
	check(GladeWorld.MOVED_VISITOR_ACORN_MEMORY in reopened_world.recent_memories(reopened_world.cast[0])
		and bool(reopened_world.notes[0].read)
		and not str(reopened_world.notes[0].get("reply", "")).is_empty(),
		"the keepsake memory and existing note reply both survive reopening")
	reopened.queue_free()
	await process_frame

	var journal := GladeJournal.new()
	journal.directory = directory
	var legacy_save: Dictionary = journal.read("world")
	legacy_save.erase("world_items")
	legacy_save["has_visitor_acorn"] = true
	legacy_save["himp_noticed_visitor_acorn"] = false
	legacy_save.erase("visitor_acorn_x")
	legacy_save.erase("visitor_acorn_y")
	legacy_save.erase("himp_visitor_acorn_notice_x")
	legacy_save.erase("himp_visitor_acorn_notice_y")
	legacy_save["saved_at"] = Time.get_unix_time_from_system() + 1.0
	check(journal.write("world", legacy_save), "write a legacy save without keepsake fields")
	var legacy: GladeWorld = WORLD.new()
	root.add_child(legacy)
	legacy.open_world(directory, false)
	check(legacy.has_visitor_acorn and not legacy.himp_noticed_visitor_acorn
		and legacy.visitor_acorn_position == GladeWorld.VISITOR_ACORN_DEFAULT_POSITION
		and legacy.terrain.visitor_acorn.visible,
		"legacy placed acorns default to their original mailbox-adjacent position")
	var no_keepsake_legacy := legacy.journal.read("world")
	no_keepsake_legacy.erase("world_items")
	no_keepsake_legacy.erase("has_visitor_acorn")
	no_keepsake_legacy.erase("himp_noticed_visitor_acorn")
	no_keepsake_legacy.erase("visitor_acorn_x")
	no_keepsake_legacy.erase("visitor_acorn_y")
	no_keepsake_legacy.erase("himp_visitor_acorn_notice_x")
	no_keepsake_legacy.erase("himp_visitor_acorn_notice_y")
	no_keepsake_legacy["saved_at"] = Time.get_unix_time_from_system() + 2.0
	legacy.journal.write("world", no_keepsake_legacy)
	var empty_legacy := WORLD.new() as GladeWorld
	root.add_child(empty_legacy)
	empty_legacy.open_world(directory, false)
	check(not empty_legacy.has_visitor_acorn and not empty_legacy.himp_noticed_visitor_acorn
		and not empty_legacy.terrain.visitor_acorn.visible,
		"older saves without an acorn still default to an empty keepsake state")
	empty_legacy.queue_free()
	legacy.queue_free()
	await process_frame
	root.size = saved_size
	for path: String in DirAccess.get_files_at(directory):
		DirAccess.remove_absolute(directory.path_join(path))
	DirAccess.remove_absolute(directory)
	print("Visitor keepsake checks: %d failed" % failed)
	quit(1 if failed > 0 else 0)

func _screen_point_for_world(glade: Control, point: Vector2) -> Vector2:
	var viewport_size: Vector2 = glade.camera.get_viewport_rect().size
	return viewport_size * 0.5 + (point - glade.camera.position) * glade.camera.zoom.x

func _click_map_world_point(glade: Control, point: Vector2) -> void:
	var screen_point := _screen_point_for_world(glade, point)
	var press := InputEventMouseButton.new()
	press.position = screen_point
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	glade.call("_handle_map_pointer", press)
	var release := InputEventMouseButton.new()
	release.position = screen_point
	release.button_index = MOUSE_BUTTON_LEFT
	glade.call("_handle_map_pointer", release)

func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failed += 1
		push_error("FAIL " + label)
