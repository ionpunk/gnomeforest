extends SceneTree

var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	await process_frame
	var directory := "user://test-%s" % Time.get_ticks_usec()
	var directory_error := DirAccess.make_dir_absolute(directory)
	if directory_error != OK:
		push_error("Cannot create the smoke save directory. Set APPDATA to a writable directory and retry.")
		quit(1)
		return
	var world := GladeWorld.new()
	root.add_child(world)
	world.open_world(directory, false)
	_check_resource_strip(directory)
	check(world.cast.size() == 9 and world.cast[3].id == "moss" and world.cast[4].id == "ripple"
		and world.cast[5].id == "owl",
		"the original residents, marsh frog, pond fish, and owl are present")
	check(world.events[0].text == "You found the glade.", "the first visit has a welcome entry")
	_check_terrain(world)
	_check_east_bridge(directory)
	_check_pond(directory)
	_check_broader_cast(directory)
	await _check_thought_history(directory)
	_check_pip_lookout(directory)
	_check_berry_sharing(directory)
	_check_western_walk(directory)
	var origin := world._cell(world.cast[0].spot)
	for landmark in GladeWorld.LANDMARKS:
		var destination := world._cell(GladeWorld.LANDMARKS[landmark])
		check(not world.map_grid.get_point_path(origin, destination).is_empty(), "reachable: " + landmark)
	check(world.leave_note("  The ferns look lovely today.  "), "write a note")
	check(world.notes[0].text == "The ferns look lovely today.", "note is normalized")
	check(world.terrain.state_tiles.get_cell_atlas_coords(Vector2i(5, 6)) == Vector2i(11, 7),
		"leaving a note updates the mailbox tile immediately")
	var mailbox_context: Dictionary = world.perception(false)[0]
	check(not mailbox_context.has("visitor_note"), "notes are private by default")
	check(mailbox_context.mailbox.unread_count == 1 and mailbox_context.offered_actions.has("read"),
		"Himp's inference sees unread-mail facts and a mailbox option")
	world.apply_thoughts({"himp": {"thought": "I should see if a note is waiting.", "action": "read"}},
		{}, {"himp": mailbox_context})
	check(not world.notes[0].read and world.cast[0].intent == "read",
		"the inference proposal starts a post visit without marking the message read")
	for tick in 420:
		world.advance()
	check(world.notes[0].read, "Himp reads the note after reaching the post")
	check(world.perception(true)[0].get("visitor_note") == world.notes[0].text, "opt-in supplies the read note to Himp")
	check(not world.perception(true)[1].has("visitor_note"), "animal context does not contain notes")
	check(world.garden == 0 and world.last_social < 0 and world.cast[0].intent == "read"
		and world.ready_for_decision(world.cast[0]),
		"without a second decision the post visit ends in waiting without other work")
	_decide(world, 0, "garden")
	for tick in 90:
		world.advance()
	check(world.garden == 1, "Himp tended the garden once")
	_decide(world, 0, "social")
	_decide(world, 1, "social")
	for tick in 90:
		world.advance()
	_decide(world, 1, "graze")
	for tick in 90:
		world.advance()
	_check_carrot_meal(directory)
	var social := false
	var meal := false
	for entry: Dictionary in world.events:
		social = social or str(entry.text).contains("shared a quiet visit")
		meal = meal or str(entry.text).contains(" ate ")
	check(social, "residents met in person")
	check(meal, "residents ate from food stores")
	var memory_index := -1
	for i in world.cast.size():
		if not world.cast[i].last_companion_id.is_empty():
			memory_index = i
			break
	check(memory_index >= 0, "a social visit gives a resident a companion to remember")
	var companion := world._remembered_companion(world.cast[maxi(0, memory_index)])
	var item_action := world.cast[0].last_item_action
	check(not item_action.is_empty(), "Himp remembers a successful item interaction")
	var prior_minute := world.minute
	check(world.persist(), "persist the world")
	world.free()
	var reopened := GladeWorld.new()
	root.add_child(reopened)
	reopened.open_world(directory, false)
	check(reopened.visits == 2 and reopened.minute >= prior_minute, "clock and visits survive reopening")
	check(reopened.notes.size() == 1 and reopened.notes[0].read, "note and read state survive reopening")
	var himp := reopened.cast[0]
	var context := reopened.perception(false)
	check(("Sat with %s at the meeting stump." % companion) in context[maxi(0, memory_index)].get("recent_events", []),
		"the returning resident can share their companion memory in model context")
	check(himp.last_item_action == item_action, "the item interaction survives reopening")
	var previous_intent := himp.intent
	reopened.apply_thoughts({"himp": {"thought": "The moss is bright.", "action": "unknown"}}, {"himp": ["garden"]})
	check(himp.thought == "The moss is bright." and himp.intent == previous_intent, "invalid model actions do not control the simulation")

	var journal := GladeJournal.new()
	journal.directory = directory
	journal.read("world")
	check(journal.write("world", {"test": true}), "write second journal revision")
	var file := FileAccess.open(directory.path_join("world-%d.json" % (journal.revision % 2)), FileAccess.WRITE)
	file.store_string("{")
	file.close()
	check(int(journal.read("world").get("minute", -1)) == prior_minute, "interrupted write leaves a readable world")

	var aged := journal.read("world")
	var away_note := "A new note for the next visit."
	aged.notes.append({"text": away_note, "minute": prior_minute, "read": false})
	aged["saved_at"] = Time.get_unix_time_from_system() - 3600
	check(journal.write("world", aged), "prepare an older save")
	var after_absence := GladeWorld.new()
	root.add_child(after_absence)
	after_absence.open_world(directory, false)
	check(after_absence.minute == prior_minute + GladeWorld.DAY, "offline catch-up advances up to one day")
	check(after_absence.notes[0].read, "catch-up preserves note memory")
	check(not after_absence.notes[1].read and after_absence.notes[1].get("reply", "").is_empty(),
		"offline catch-up leaves new mail unread without an inference proposal")
	check(after_absence.persist() and not journal.read("world").notes[1].read,
		"unread state survives a safe save")
	var recap: String = after_absence.events[0].text
	check(recap.contains("1440 glade minutes away"), "the journal recap gives the simulated absence duration")
	check(not recap.contains("Himp read") and not recap.contains("garden") and not recap.contains("stump"),
		"the journal recap does not invent new mail, garden, or meeting decisions")
	check(not recap.contains(away_note), "the recap does not quote the note")
	after_absence.free()
	_check_meal_recaps(directory)

	var legacy := journal.read("world")
	for state: Dictionary in legacy.actors.values():
		state.erase("last_companion_id")
		state.erase("last_item_action")
	legacy["saved_at"] = Time.get_unix_time_from_system() + 1.0
	check(journal.write("world", legacy), "prepare a save from before resident memories")
	var legacy_world := GladeWorld.new()
	root.add_child(legacy_world)
	legacy_world.open_world(directory, false)
	check(legacy_world.minute == legacy.minute and legacy_world.visits == int(legacy.visits) + 1,
		"an older save still restores its clock and visits")
	check(legacy_world.events[0].text == "You returned to the glade.", "an immediate return has no recap")
	for actor_context in legacy_world.perception(false):
		check(actor_context.get("recent_events", []).is_empty(),
			"older save starts without recent memories for " + str(actor_context.id))
	legacy_world.free()
	await _check_resident_panel(directory, legacy)
	await _check_fluffy_rename(directory)
	await _check_resident_portraits(directory)
	await _check_pause(directory)
	await _check_exploration(directory)
	await _check_camera_follow(directory)
	await _check_note_history(directory)
	await _check_journal_days(directory)
	await _check_brook_ambience(directory)

	var brain := GladeBrain.new()
	root.add_child(brain)
	check(brain.valid_endpoint({"mode":1, "url":"http://[::1]:11434/v1/chat/completions"}), "IPv6 loopback is accepted")
	check(not brain.valid_endpoint({"mode":1, "url":"http://127.0.0.1:80@example.com/v1"}), "local mode checks the actual host")
	check(brain.valid_endpoint({"mode":2, "url":"https://api.example.com/v1/chat/completions"}), "cloud mode accepts HTTPS")
	check(not brain.valid_endpoint({"mode":2, "url":"http://api.example.com/v1/chat/completions"}), "cloud mode requires HTTPS")
	var args := OS.get_cmdline_user_args()
	if args.size() == 2:
		await _model(brain, reopened, args[0], args[1])
	brain.queue_free()
	await process_frame
	reopened.free()
	for path in DirAccess.get_files_at(directory):
		DirAccess.remove_absolute(directory.path_join(path))
	DirAccess.remove_absolute(directory)
	print("Glade smoke tests: %d failed" % failures)
	quit(0 if failures == 0 else 1)

func _check_western_walk(parent_directory: String) -> void:
	var directory := parent_directory.path_join("western-walk")
	DirAccess.make_dir_absolute(directory)
	var world := GladeWorld.new()
	root.add_child(world)
	world.open_world(directory, false)
	var bramble := world.cast[2]
	check(world.last_western_visit_day == -1, "a new world starts without a western visit")
	check(not world._can_do(bramble, "western_walk"), "Bramble's western walk is an afternoon routine")
	world.minute = 16 * 60
	_decide(world, 2, "western_walk")
	for step in 200:
		world.advance()
		if bramble.intent == "western_walk" and bramble.spot.x < 0.0 and not bramble.trail.is_empty():
			break
	check(bramble.intent == "western_walk" and bramble.spot.x < 0.0 and not bramble.trail.is_empty(),
		"Bramble's approved route leaves the clearing along the western trail")
	check(not world._can_do(world.cast[0], "western_walk") and not world._can_do(world.cast[1], "western_walk"),
		"the western walk is available only to Bramble")
	check(world.activity(bramble) == "Walking to the western pines", "the resident panel names the western trail destination")
	var saved_spot := bramble.spot
	var saved_trail := bramble.trail.duplicate()
	check(world.persist(), "save while Bramble is walking through the western forest")
	world.free()

	var journal := GladeJournal.new()
	journal.directory = directory
	var saved := journal.read("world")
	saved.erase("last_western_visit_day")
	saved["saved_at"] = Time.get_unix_time_from_system() + 1.0
	check(journal.write("world", saved), "simulate a save with no recorded western visit day")
	var reopened := GladeWorld.new()
	root.add_child(reopened)
	reopened.open_world(directory, false)
	bramble = reopened.cast[2]
	check(reopened.last_western_visit_day == -1, "a save without a western visit day can reopen")
	check(bramble.spot == saved_spot and bramble.trail == saved_trail and bramble.intent == "western_walk",
		"reopening preserves Bramble's negative coordinates and remaining waypoints")

	var visit_day := floori(float(reopened.minute) / GladeWorld.DAY)
	var day_end := (visit_day + 1) * GladeWorld.DAY
	var arrivals := 0
	var returned := false
	var return_started := false
	while reopened.minute < day_end:
		reopened.advance()
		for entry: Dictionary in reopened.events:
			if entry.minute == reopened.minute and entry.text == "Bramble walked to the western pines.":
				arrivals += 1
				check(bramble.spot == GladeWorld.LANDMARKS.western_pines and bramble.trail.is_empty(),
					"the journal records arrival at the western pines")
		if arrivals == 1 and not return_started and reopened.ready_for_decision(bramble):
			_decide(reopened, 2, "brook")
			return_started = true
		if arrivals > 0 and bramble.spot.x >= 0.0 and bramble.intent != "western_walk":
			returned = true
	check(arrivals == 1 and reopened.last_western_visit_day == visit_day,
		"Bramble visits the western pines once after reopening")
	check(returned, "a second decision brings Bramble back to the glade")
	check(reopened.persist() and int(journal.read("world").last_western_visit_day) == visit_day,
		"the visit day survives saving")
	reopened.free()

	var arrived_save := journal.read("world")
	arrived_save["saved_at"] = Time.get_unix_time_from_system() - 2.2 * GladeWorld.STEP
	check(journal.write("world", arrived_save), "prepare a quiet return after an earlier western walk")
	var quiet_return := GladeWorld.new()
	root.add_child(quiet_return)
	quiet_return.open_world(directory, false)
	var quiet_recap: String = quiet_return.events[0].text
	check(quiet_recap.contains("glade minutes away") and not quiet_recap.contains("western pines"),
		"an earlier western walk stays out of a quiet return recap")
	quiet_return.free()

	var saved_position := Vector2(saved.actors.bramble.x, saved.actors.bramble.y)
	saved["saved_at"] = Time.get_unix_time_from_system() - (
		_route_tick_budget(saved_position, saved_trail) + 2.2) * GladeWorld.STEP
	check(journal.write("world", saved), "age a save to finish the western walk during catch-up")
	var caught_up := GladeWorld.new()
	root.add_child(caught_up)
	caught_up.open_world(directory, false)
	var walk_recap: String = caught_up.events[0].text
	check(walk_recap.contains("glade minutes away") and walk_recap.ends_with("Bramble visited the western pines."),
		"the return journal mentions a western walk completed during the absence")
	caught_up.free()
	for path in DirAccess.get_files_at(directory):
		DirAccess.remove_absolute(directory.path_join(path))
	DirAccess.remove_absolute(directory)

func _check_pip_lookout(parent_directory: String) -> void:
	var directory := parent_directory.path_join("pip-lookout")
	DirAccess.make_dir_absolute(directory)
	var world := GladeWorld.new()
	root.add_child(world)
	world.open_world(directory, false)
	var pip := world.cast[1]
	var arrival_text := "Fluffy reached the far-bank lookout."
	var saved_spot := Vector2.ZERO
	var saved_trail: Array[Vector2] = []
	var bridge_saved := false
	var arrivals := 0
	var returned_west := false
	world.minute = 14 * 60
	_decide(world, 1, "lookout")
	var return_started := false
	while world.minute < GladeWorld.DAY:
		world.advance()
		if not bridge_saved and pip.intent == "lookout" and pip.spot.x == 368.0 and not pip.trail.is_empty():
			check(world.minute >= 14 * 60, "Fluffy crosses after the midday gathering window")
			saved_spot = pip.spot
			saved_trail.assign(pip.trail)
			bridge_saved = world.persist()
		for entry: Dictionary in world.events:
			if entry.minute == world.minute and entry.text == arrival_text:
				arrivals += 1
				check(pip.spot == GladeWorld.LANDMARKS.lookout, "Fluffy's journal entry records arrival at the lookout")
		if arrivals == 1 and not return_started and world.ready_for_decision(pip):
			_decide(world, 1, "den")
			return_started = true
		if arrivals > 0 and pip.spot.x < 320.0:
			returned_west = true
	check(bridge_saved, "save Fluffy halfway across the bridge on an approved trip")
	check(arrivals == 1 and returned_west, "Fluffy visits once and returns west on an approved trip")
	world.free()

	var journal := GladeJournal.new()
	journal.directory = directory
	var saved := journal.read("world")
	saved.erase("last_lookout_visit_day")
	saved["saved_at"] = Time.get_unix_time_from_system() + 1.0
	check(journal.write("world", saved), "prepare an older mid-crossing save without a lookout day")
	var reopened := GladeWorld.new()
	root.add_child(reopened)
	reopened.open_world(directory, false)
	pip = reopened.cast[1]
	check(pip.spot == saved_spot and pip.trail == saved_trail and pip.intent == "lookout",
		"reopening preserves Fluffy's mid-crossing route")
	arrivals = 0
	returned_west = false
	return_started = false
	while reopened.minute < GladeWorld.DAY:
		reopened.advance()
		for entry: Dictionary in reopened.events:
			if entry.minute == reopened.minute and entry.text == arrival_text:
				arrivals += 1
		if arrivals == 1 and not return_started and reopened.ready_for_decision(pip):
			_decide(reopened, 1, "den")
			return_started = true
		if arrivals > 0 and pip.spot.x < 320.0:
			returned_west = true
	check(arrivals == 1 and returned_west, "the reopened trip finishes once and Fluffy returns west")
	check(reopened.persist() and int(journal.read("world").get("last_lookout_visit_day", -1)) == 0,
		"Fluffy's completed lookout day survives saving")
	reopened.minute = 15 * 60
	pip.hunger = 70.0
	reopened.foods = reopened.forage_ecology.reset(reopened.minute)
	reopened.last_lookout_visit_day = -1
	check(reopened._can_do(pip, "graze"), "Fluffy's hunger takes priority over the lookout")
	reopened.minute = 21 * 60
	check(reopened._can_do(pip, "den"), "Fluffy's night rest takes priority over the lookout")
	reopened.free()
	for path in DirAccess.get_files_at(directory):
		DirAccess.remove_absolute(directory.path_join(path))
	DirAccess.remove_absolute(directory)

func _check_fluffy_rename(parent_directory: String) -> void:
	var directory := parent_directory.path_join("fluffy-rename")
	DirAccess.make_dir_absolute(directory)
	var world := GladeWorld.new()
	root.add_child(world)
	world.open_world(directory, false)
	var rabbit := world.cast[1]
	check(rabbit.id == "pip" and rabbit.label == "Fluffy",
		"the rabbit keeps the internal pip id under the Fluffy label")
	var legacy_entry := "Pip reached the far-bank lookout."
	var legacy_thought := "Pip hopped across the bridge."
	world.record(legacy_entry)
	rabbit.spot = Vector2(320, 112)
	rabbit.trail.assign([Vector2(312, 112), Vector2(320, 112)])
	rabbit.intent = "lookout"
	rabbit.until = world.minute + 90
	rabbit.hunger = 40.0
	rabbit.thought = legacy_thought
	rabbit.thought_history.assign(["Pip ate clover.", legacy_thought])
	rabbit.last_companion_id = "bramble"
	rabbit.last_item_action = "graze"
	world.carrot_growth = 2
	world.garden = 5
	var saved_minute := world.minute
	check(world.persist(), "prepare a save carrying historical Pip text and progress")
	world.free()

	var journal := GladeJournal.new()
	journal.directory = directory
	var saved := journal.read("world")
	saved.saved_at = Time.get_unix_time_from_system() + 1.0
	check(journal.write("world", saved), "date the rename save so reopening skips catch-up")
	var reopened := GladeWorld.new()
	root.add_child(reopened)
	reopened.open_world(directory, false)
	rabbit = reopened.cast[1]
	check(reopened.minute == saved_minute and rabbit.id == "pip" and rabbit.label == "Fluffy",
		"an existing save resolves the same resident and clock after the rename")
	check(rabbit.spot == Vector2(320, 112) and rabbit.trail.size() == 2 and rabbit.intent == "lookout"
		and rabbit.until == saved_minute + 90 and is_equal_approx(rabbit.hunger, 40.0),
		"the saved route, routine, and needs survive the rename")
	check(reopened.carrot_growth == 2 and reopened.garden == 5 and reopened.visits == 2,
		"garden progress and the visit count survive the rename")
	check(rabbit.thought == legacy_thought and "Pip ate clover." in rabbit.thought_history,
		"historical thought text stays as written")
	check(_count_events(reopened, legacy_entry) == 1, "historical journal entries keep their original wording")
	check(rabbit.last_companion_id == "bramble" and rabbit.last_item_action == "graze"
		and "Sat with Bramble at the meeting stump." in reopened.recent_memories(rabbit),
		"relationships and memories survive the rename")
	reopened.minute = 14 * 60 + 30
	reopened.last_lookout_visit_day = -1
	rabbit.intent = "lookout"
	rabbit.spot = GladeWorld.LANDMARKS.lookout
	reopened._arrive(rabbit)
	check(_count_events(reopened, "Fluffy reached the far-bank lookout.") == 1,
		"new journal entries use the Fluffy label")
	check(_count_events(reopened, legacy_entry) == 1,
		"renaming does not rewrite the historical journal entry")
	reopened.free()

	var viewport := SubViewport.new()
	viewport.size = Vector2i(1200, 760)
	root.add_child(viewport)
	var glade := preload("res://glade.tscn").instantiate()
	glade.settings_file.directory = directory
	glade.process_mode = Node.PROCESS_MODE_DISABLED
	viewport.add_child(glade)
	await process_frame
	glade._open_resident(1)
	check(glade.portrait_buttons[1].text == "Fluffy" and glade.resident_name.text == "Fluffy",
		"resident panels show the Fluffy label")
	check(glade.world.cast[1].id == "pip", "the resident panel keeps the internal pip identity")
	viewport.free()
	for path in DirAccess.get_files_at(directory):
		DirAccess.remove_absolute(directory.path_join(path))
	DirAccess.remove_absolute(directory)

func _check_resident_panel(parent_directory: String, saved: Dictionary) -> void:
	var directory := parent_directory.path_join("resident-panel")
	DirAccess.make_dir_absolute(directory)
	var journal := GladeJournal.new()
	journal.directory = directory
	saved.saved_at = Time.get_unix_time_from_system() + 1.0
	saved.actors.himp.last_companion_id = "pip"
	saved.actors.himp.last_item_action = "garden"
	saved.actors.himp.thought = "A quiet spring morning under the widest branches. ".repeat(10)
	saved.actors.pip.last_companion_id = "bramble"
	saved.actors.pip.last_item_action = "graze"
	saved.actors.bramble.erase("last_item_action")
	saved.actors.bramble.erase("last_companion_id")
	saved.notes.back().text = "A longer note from a visitor to the glade. ".repeat(5)
	check(journal.write("world", saved), "prepare resident memories and missing legacy fields")
	var glade := preload("res://glade.tscn").instantiate()
	glade.settings_file.directory = directory
	glade.process_mode = Node.PROCESS_MODE_DISABLED
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1200, 760)
	root.add_child(viewport)
	viewport.add_child(glade)
	check(glade.world.visits == int(saved.visits) + 1 and int(glade.brain.settings.mode) == 0,
		"the playable scene reopens the test profile in offline mode")
	var expected: Array[String] = [
		"Sat with Fluffy at the meeting stump.\nI remember the carrot leaves being smaller last time I tended them.",
		"Sat with Bramble at the meeting stump.\nI remember finding the tender clover here.",
		"No memories yet."
	]
	for i in [0, 1, 2, 0]:
		glade.portrait_buttons[i].pressed.emit()
		glade.resident_tabs.current_tab = 2
		check(glade.memory_text.text == expected[i], "journal shows the saved memories for " + glade.world.cast[i].label)
	for size in [Vector2(1200, 760), Vector2(1600, 900)]:
		viewport.size = Vector2i(size)
		glade.resident_tabs.current_tab = 1
		await process_frame
		await process_frame
		var safe_area := Rect2(Vector2(18, 18), size - Vector2(36, 36)).grow(1)
		check(safe_area.encloses(glade.resident_panel.get_global_rect()),
			"journal and its controls fit at %dx%d" % [size.x, size.y])
		if size.x == 1200:
			var scrollbar: VScrollBar = glade.thought_scroll.get_v_scroll_bar()
			check(scrollbar.visible and scrollbar.max_value > scrollbar.page,
				"a long thought remains readable by scrolling")
			glade.thought_scroll.scroll_vertical = 30
			glade.portrait_buttons[1].pressed.emit()
			check(glade.thought_scroll.scroll_vertical == 0, "switching residents starts at the top of their thought")
			glade.portrait_buttons[0].pressed.emit()
	viewport.free()
	for path in DirAccess.get_files_at(directory):
		DirAccess.remove_absolute(directory.path_join(path))
	DirAccess.remove_absolute(directory)

func _check_resident_portraits(parent_directory: String) -> void:
	var directory := parent_directory.path_join("resident-portraits")
	DirAccess.make_dir_absolute(directory)
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1200, 760)
	root.add_child(viewport)
	var glade := preload("res://glade.tscn").instantiate()
	glade.settings_file.directory = directory
	viewport.add_child(glade)
	glade.world._interactive = false
	for size in [Vector2i(1200, 760), Vector2i(1600, 900)]:
		viewport.size = size
		await process_frame
		await process_frame
		var safe_area := Rect2(Vector2(18, 18), Vector2(size - Vector2i(36, 36))).grow(1)
		check(safe_area.encloses(glade.portrait_panel.get_global_rect()), "portraits fit at %s" % size)
		var tabs: TabBar = glade.resident_tabs.get_tab_bar()
		for index in glade.world.cast.size():
			var button: Button = glade.portrait_buttons[index]
			var resident: GladeResident = glade.world.cast[index]
			check(button.visible and button.icon != null and button.text == resident.label,
				"%s has a labeled portrait at %s" % [resident.label, size])
			_click_control(viewport, button.get_global_rect().get_center())
			check(glade.resident_panel.visible and glade.resident_name.text == resident.label,
				"clicking %s opens their details at %s" % [resident.label, size])
			await process_frame
			check(safe_area.encloses(glade.resident_panel.get_global_rect()), "resident details fit at %s" % size)
			for tab in 5:
				_click_control(viewport, tabs.global_position + tabs.get_tab_rect(tab).get_center())
				check(tabs.current_tab == tab and glade.resident_tabs.get_current_tab_control().visible,
					"mouse opens %s for %s at %s" % [tabs.get_tab_title(tab), resident.label, size])
			_click_control(viewport, glade.close_resident_button.get_global_rect().get_center())
			check(not glade.resident_panel.visible and button.has_focus(), "Close restores focus to the selected portrait")
			_press_key(viewport, KEY_ENTER)
			_press_key(viewport, KEY_ESCAPE)
			check(not glade.resident_panel.visible and button.has_focus(), "Escape restores focus to the selected portrait")
			_press_key(viewport, KEY_ENTER)
			check(glade.resident_panel.visible and glade.selected == index and tabs.has_focus(),
				"keyboard opens %s and focuses their tabs at %s" % [resident.label, size])
			glade.resident_tabs.current_tab = 0
			check(glade.activity.text == glade.world.activity(resident)
				and is_equal_approx(glade.hunger_bar.value, resident.hunger),
				"Stats shows %s's activity and hunger" % resident.label)
			for tab in [1, 2, 3, 4]:
				_press_key(viewport, KEY_RIGHT)
				check(tabs.current_tab == tab and glade.resident_tabs.get_current_tab_control().visible,
					"keyboard opens %s for %s at %s" % [tabs.get_tab_title(tab), resident.label, size])
			for tab in 4:
				_press_key(viewport, KEY_LEFT)
			check(tabs.current_tab == 0 and glade.activity.is_visible_in_tree(), "keyboard returns to Stats")
			_press_key(viewport, KEY_TAB, true)
			check(glade.close_resident_button.has_focus(), "Close is reachable from the tabs by keyboard")
			_press_key(viewport, KEY_ENTER)
			check(not glade.resident_panel.visible and button.has_focus(), "keyboard Close returns focus to the portrait")
	var himp: GladeResident = glade.world.cast[0]
	glade._open_resident(0)
	himp.hunger = 100.0
	himp.intent = "forage"
	glade.world.changed.emit()
	check(glade.hunger_bar.tooltip_text == "Hunger: Very hungry" and is_equal_approx(glade.hunger_bar.value, 100.0)
		and glade.mood.text == "Mood: Looking for a bite", "Stats reflects urgent hunger")
	glade.world._arrive(himp)
	glade.world.changed.emit()
	check(glade.hunger_bar.tooltip_text == "Hunger: Peckish" and is_equal_approx(glade.hunger_bar.value, himp.hunger)
		and glade.mood.text == "Mood: Content", "a meal updates hunger and mood")
	var bramble: GladeResident = glade.world.cast[2]
	glade._open_resident(2)
	glade.world._choose(bramble, "western_walk")
	glade.world.changed.emit()
	check(glade.activity.text == glade.world.activity(bramble) and glade.mood.text == "Mood: Curious",
		"Stats follows Bramble's activity and mood")
	var residents: Array[GladeResident] = glade.world.cast.duplicate()
	glade.world.cast.clear()
	glade.world.changed.emit()
	check(glade.portrait_empty.visible and not glade.resident_panel.visible
		and glade.portrait_buttons.all(func(button: Button) -> bool: return not button.visible),
		"the portraits have an offline loading state")
	glade.world.cast.assign(residents)
	glade.world.changed.emit()
	check(not glade.portrait_empty.visible and glade.portrait_buttons.all(func(button: Button) -> bool: return button.visible),
		"portraits appear when the residents arrive")
	viewport.free()
	for path in DirAccess.get_files_at(directory):
		DirAccess.remove_absolute(directory.path_join(path))
	DirAccess.remove_absolute(directory)

func _check_pause(parent_directory: String) -> void:
	var directory := parent_directory.path_join("pause")
	DirAccess.make_dir_absolute(directory)
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1200, 760)
	root.add_child(viewport)
	var glade := preload("res://glade.tscn").instantiate()
	glade.settings_file.directory = directory
	viewport.add_child(glade)
	await process_frame
	glade.brain.configure({"mode": 1, "url": "http://127.0.0.1:11434/v1/chat/completions", "model": "pause-check", "interval": 5, "share_note": false}, "")
	glade._reset_thought_timer()
	glade.world.accumulator = GladeWorld.STEP - 0.01
	var minute: int = glade.world.minute
	var positions: Array[Vector2] = []
	for actor: GladeResident in glade.world.cast:
		positions.append(actor.position)
	glade.pause_button.pressed.emit()
	check(glade.is_paused and not glade.world.can_process() and glade.thought_timer.is_stopped(),
		"Pause control freezes the world and stops new model requests")
	check(glade.pause_button.text == "Resume" and glade.status.text.begins_with("Paused"),
		"paused state is visible and offers Resume")
	await create_timer(0.65).timeout
	check(glade.world.minute == minute, "the simulation clock does not advance while paused")
	for i in positions.size():
		check(glade.world.cast[i].position == positions[i], "resident position stays fixed while paused")
	var prior_thought: String = glade.world.cast[0].thought
	glade._on_thoughts({"himp": {"thought": "A late reply", "action": "garden"}}, "Model connected")
	check(glade.world.cast[0].thought == prior_thought, "a model reply received while paused is ignored")
	glade.pause_button.pressed.emit()
	check(not glade.is_paused and glade.world.can_process() and not glade.thought_timer.is_stopped(),
		"Resume restores world processing and the inference timer")
	glade.world._process(GladeWorld.STEP)
	check(glade.world.minute == minute + 1, "the simulation continues from its paused clock")
	viewport.free()
	for path in DirAccess.get_files_at(directory):
		DirAccess.remove_absolute(directory.path_join(path))
	DirAccess.remove_absolute(directory)

func _check_exploration(parent_directory: String) -> void:
	var directory := parent_directory.path_join("exploration")
	DirAccess.make_dir_absolute(directory)
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1200, 760)
	root.add_child(viewport)
	var glade := preload("res://glade.tscn").instantiate()
	glade.settings_file.directory = directory
	viewport.add_child(glade)
	glade.world._interactive = false
	await process_frame
	check(viewport.get_camera_2d() == glade.camera, "the playable view uses a Camera2D")
	check(not glade.info_panel.visible and not glade.journal_panel.visible,
		"the map opens with the two popovers closed")
	glade.info_button.button_pressed = true
	check(glade.info_panel.visible and glade.clock.text.begins_with("Day 1"), "glade popover shows the clock")
	glade.info_button.button_pressed = false

	for size in [Vector2i(1200, 760), Vector2i(1600, 900), Vector2i(2560, 1080)]:
		viewport.size = size
		await process_frame
		await process_frame
		var surface := glade.get_node("GladeOverlay/HUD/MapInput") as Control
		check(surface.size == Vector2(size), "map fills the %dx%d viewport" % [size.x, size.y])
		var safe_area := Rect2(Vector2(18, 18), Vector2(size) - Vector2(36, 36)).grow(1)
		check(safe_area.encloses(glade.journal_button.get_global_rect()),
			"journal toggle fits at %dx%d" % [size.x, size.y])
		await _zoom_map(glade, Vector2(size) * 0.5, MOUSE_BUTTON_WHEEL_DOWN, 16)
		_drag_map(glade, Vector2(size) * 0.5, Vector2(-4096, -4096))
		check(_camera_within_forest(viewport), "zoomed-out map stays in bounds at %dx%d" % [size.x, size.y])
		await _zoom_map(glade, Vector2(size) * 0.5, MOUSE_BUTTON_WHEEL_UP, 5)
		_drag_map(glade, Vector2(size) * 0.5, Vector2(4096, 4096))
		check(_camera_within_forest(viewport), "zoomed-in map stays in bounds at %dx%d" % [size.x, size.y])

	viewport.size = Vector2i(1200, 760)
	await process_frame
	glade.camera.center_on_glade()
	await create_timer(0.4).timeout
	var map_start: Vector2 = glade.camera.position
	var map_click := InputEventMouseButton.new()
	map_click.button_index = MOUSE_BUTTON_LEFT
	map_click.pressed = true
	map_click.position = glade.minimap.size - Vector2(16, 16)
	glade.minimap._gui_input(map_click)
	await create_timer(0.4).timeout
	check(glade.camera.position.x > map_start.x and _camera_within_forest(viewport),
		"clicking the minimap moves the camera toward the selected forest area")
	map_click.pressed = false
	glade.minimap._gui_input(map_click)
	var minimap_start := Vector2(82, 72)
	map_click.pressed = true
	map_click.position = minimap_start
	glade.minimap._gui_input(map_click)
	var drag_camera_start: Vector2 = glade.camera.position
	var minimap_motion := InputEventMouseMotion.new()
	minimap_motion.position = Vector2(112, 72)
	minimap_motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	glade.minimap._gui_input(minimap_motion)
	await process_frame
	var drag_camera_middle: Vector2 = glade.camera.position
	minimap_motion.position = Vector2(148, 72)
	glade.minimap._gui_input(minimap_motion)
	await create_timer(0.4).timeout
	var drag_camera_end: Vector2 = glade.camera.position
	map_click.pressed = false
	glade.minimap._gui_input(map_click)
	check(not drag_camera_middle.is_equal_approx(drag_camera_start)
		and not drag_camera_end.is_equal_approx(drag_camera_middle),
		"holding and dragging across the minimap continuously pans the camera")
	check(_camera_within_forest(viewport), "minimap dragging keeps the camera inside forest bounds")
	check(Rect2(Vector2(18, 18), Vector2(viewport.size) - Vector2(36, 36)).encloses(glade.minimap.get_global_rect()),
		"the minimap stays inside the supported viewport safe area")
	glade.camera.center_on_glade()
	await create_timer(0.4).timeout
	var anchor := Vector2(540, 340)
	var anchor_before := viewport.get_canvas_transform().affine_inverse() * anchor
	var zoom_before: float = glade.camera.zoom.x
	await _zoom_map(glade, anchor, MOUSE_BUTTON_WHEEL_UP, 1)
	await create_timer(0.4).timeout
	var anchor_after := viewport.get_canvas_transform().affine_inverse() * anchor
	check(glade.camera.zoom.x > zoom_before and anchor_before.distance_to(anchor_after) < 1.0,
		"wheel zoom keeps the world point beneath the cursor")
	var drag_start: Vector2 = glade.camera.position
	_drag_map(glade, anchor, Vector2(90, 42))
	check(glade.camera.position.x < drag_start.x and glade.camera.position.y < drag_start.y,
		"a drag pans the camera without selecting a resident")
	check(not glade.journal_panel.visible, "dragging does not open the journal")
	var key := InputEventKey.new()
	key.physical_keycode = KEY_D
	key.keycode = KEY_D
	key.pressed = true
	var keyboard_start: Vector2 = glade.camera.position
	viewport.push_input(key, true)
	check(glade.camera.position.x > keyboard_start.x, "WASD pans the camera through the viewport input path")
	key.pressed = false
	viewport.push_input(key, true)

	glade.camera.center_on_glade()
	var pip: GladeResident = glade.world.cast[1]
	_click_world_point(glade, pip.position - Vector2(0, 12))
	check(glade.resident_panel.visible and glade.selected == 1, "clicking a resident opens their details")
	glade.journal_button.button_pressed = true
	check(glade.journal_panel.visible and not glade.resident_panel.visible,
		"Journal opens the glade-wide log")
	glade.journal_button.button_pressed = false
	check(not glade.journal_panel.visible, "the journal toggle closes the popover")

	var bramble: GladeResident = glade.world.cast[2]
	bramble.position = GladeWorld.LANDMARKS.western_pines
	await _zoom_map(glade, Vector2(600, 380), MOUSE_BUTTON_WHEEL_UP, 2)
	await create_timer(0.4).timeout
	var chosen_zoom: Vector2 = glade.camera.zoom
	var view := viewport.get_visible_rect()
	check(not view.has_point(viewport.get_canvas_transform() * bramble.position),
		"Bramble is offscreen before using Show on map")
	glade.portrait_buttons[2].pressed.emit()
	glade.show_on_map_button.pressed.emit()
	await create_timer(0.4).timeout
	check(not glade.resident_panel.visible and glade.selected == 2, "Show on map closes the resident details on Bramble")
	check(view.has_point(viewport.get_canvas_transform() * bramble.position), "Show on map reveals the selected resident")
	check(glade.camera.zoom == chosen_zoom and _camera_within_forest(viewport),
		"Show on map respects zoom and forest bounds")

	for resident_index in range(3):
		var shortcut := InputEventKey.new()
		shortcut.keycode = KEY_1 + resident_index
		shortcut.pressed = true
		glade._unhandled_key_input(shortcut)
		await create_timer(0.4).timeout
		check(glade.selected == resident_index and glade.resident_panel.visible and glade.portrait_buttons[resident_index].button_pressed,
			"number key %d selects the matching resident and opens their details" % (resident_index + 1))
		check(view.has_point(viewport.get_canvas_transform() * glade.world.cast[resident_index].position),
			"number key %d reveals the selected resident" % (resident_index + 1))
		check(glade.camera.zoom == chosen_zoom and _camera_within_forest(viewport),
			"number key %d keeps zoom and camera bounds" % (resident_index + 1))

	glade._open_note()
	var selected_before_typing: int = glade.selected
	var camera_before_typing: Vector2 = glade.camera.position
	var typed_shortcut := InputEventKey.new()
	typed_shortcut.keycode = KEY_1
	typed_shortcut.pressed = true
	glade._unhandled_key_input(typed_shortcut)
	check(glade.selected == selected_before_typing and glade.camera.position == camera_before_typing,
		"resident shortcuts are ignored while a text field has focus")
	glade.note_dialog.hide()

	viewport.free()
	for path in DirAccess.get_files_at(directory):
		DirAccess.remove_absolute(directory.path_join(path))
	DirAccess.remove_absolute(directory)

func _check_camera_follow(parent_directory: String) -> void:
	var directory := parent_directory.path_join("camera-follow")
	DirAccess.make_dir_absolute(directory)
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1200, 760)
	root.add_child(viewport)
	var glade := preload("res://glade.tscn").instantiate()
	glade.settings_file.directory = directory
	viewport.add_child(glade)
	glade.world._interactive = false
	await process_frame
	glade.world.set_inference_available(true)
	var bramble: GladeResident = glade.world.cast[2]
	glade.world.minute = 16 * 60
	_decide(glade.world, 2, "western_walk")
	bramble.position = bramble.spot
	await _zoom_map(glade, Vector2(600, 380), MOUSE_BUTTON_WHEEL_UP, 2)
	await create_timer(0.4).timeout
	var zoom_before: Vector2 = glade.camera.zoom
	glade.portrait_buttons[2].pressed.emit()
	await process_frame
	check(glade.follow_button.is_visible_in_tree() and glade.follow_button.focus_mode == Control.FOCUS_ALL,
		"Follow is available from Bramble's details and can receive keyboard focus")
	glade.follow_button.pressed.emit()
	await process_frame
	check(not glade.resident_panel.visible and glade.stop_follow_button.visible,
		"following closes the resident details and provides a visible stop control")
	var camera_start: Vector2 = glade.camera.position
	while not bramble.trail.is_empty():
		glade.world.advance()
		bramble.step_visual(GladeWorld.STEP)
		await process_frame
	await create_timer(0.4).timeout
	check(bramble.spot == GladeWorld.LANDMARKS.western_pines and glade.camera.position.x < camera_start.x,
		"the camera follows Bramble on his real western walk")
	check(viewport.get_visible_rect().has_point(viewport.get_canvas_transform() * bramble.position)
		and glade.camera.zoom == zoom_before and _camera_within_forest(viewport),
		"the moving resident stays visible at the chosen zoom inside forest bounds")

	glade.stop_follow_button.pressed.emit()
	check(not glade.stop_follow_button.visible, "the stop control ends camera follow")
	var prior_sleep_states: Array[Dictionary] = []
	for resident: GladeResident in glade.world.cast:
		prior_sleep_states.append({"intent": resident.intent, "trail": resident.trail.duplicate()})
		resident.intent = "den"
		resident.trail.clear()
	glade._refresh_sleep_cues()
	check(glade.world.cast.size() == 9, "the smoke fixture covers the full resident cast")
	for resident: GladeResident in glade.world.cast:
		var cue := resident.get_node("SleepCue") as GladeSleepCue
		check(cue.visible and cue.get_child_count() == 3,
			"sleep bubbles appear for %s while resting at destination" % resident.id)
	var sleeper: GladeResident = glade.world.cast[0]
	var sleep_cue := sleeper.get_node("SleepCue") as GladeSleepCue
	var main_bubble := sleep_cue.get_child(0) as Sprite2D
	var alpha_bounds := main_bubble.texture.get_image().get_used_rect()
	var bubble_bottom := sleep_cue.position.y + main_bubble.position.y \
		- main_bubble.texture.get_height() * main_bubble.scale.y * 0.5 \
		+ alpha_bounds.end.y * main_bubble.scale.y
	check(bubble_bottom <= -16.0, "sleep bubbles stay above each resident's 32-pixel head")
	sleeper.trail = [sleeper.position + Vector2(24, 0)]
	glade._refresh_sleep_cues()
	check(not sleep_cue.visible, "the sleep cue hides while the resident is walking")
	sleeper.trail.clear()
	sleeper.intent = "garden"
	glade._refresh_sleep_cues()
	check(not sleep_cue.visible, "the sleep cue hides as soon as the activity changes")
	for index in glade.world.cast.size():
		var resident: GladeResident = glade.world.cast[index]
		resident.intent = prior_sleep_states[index].intent
		resident.trail = prior_sleep_states[index].trail
	glade._refresh_sleep_cues()
	glade._open_resident(2)
	var double_click := InputEventMouseButton.new()
	double_click.button_index = MOUSE_BUTTON_LEFT
	double_click.pressed = true
	double_click.double_click = true
	glade.portrait_buttons[2].gui_input.emit(double_click)
	check(glade.selected == 2 and not glade.resident_panel.visible
		and glade.camera._followed_resident == glade.world.cast[2],
		"double-clicking a portrait follows that resident and closes the details panel")
	glade.camera.stop_following()
	glade.portrait_buttons[2].pressed.emit()
	glade.follow_button.pressed.emit()
	glade.pause_button.pressed.emit()
	var key := InputEventKey.new()
	key.keycode = KEY_D
	key.physical_keycode = KEY_D
	key.pressed = true
	var before_key: Vector2 = glade.camera.position
	viewport.push_input(key, true)
	key.pressed = false
	viewport.push_input(key, true)
	check(not glade.stop_follow_button.visible and glade.camera.position.x > before_key.x,
		"a pan key ends follow and moves the camera while the simulation is paused")
	glade.pause_button.pressed.emit()
	glade.portrait_buttons[2].pressed.emit()
	glade.follow_button.pressed.emit()
	var before_drag: Vector2 = glade.camera.position
	_drag_map(glade, Vector2(600, 380), Vector2(-96, 0))
	var manual_position: Vector2 = glade.camera.position
	check(not glade.stop_follow_button.visible and manual_position.x > before_drag.x,
		"dragging ends follow and moves the camera")
	bramble.position += Vector2(48, 0)
	await process_frame
	await process_frame
	check(glade.camera.position == manual_position and _camera_within_forest(viewport),
		"resident movement leaves the manually positioned camera in bounds")
	viewport.free()
	for path in DirAccess.get_files_at(directory):
		DirAccess.remove_absolute(directory.path_join(path))
	DirAccess.remove_absolute(directory)

func _camera_within_forest(viewport: Viewport) -> bool:
	var inverse := viewport.get_canvas_transform().affine_inverse()
	var bounds: Rect2 = GladeWorld.GLADE_TERRAIN.WORLD_BOUNDS.grow(0.5)
	var top_left := inverse * Vector2.ZERO
	var bottom_right := inverse * viewport.get_visible_rect().size
	return bounds.has_point(top_left) and bounds.has_point(bottom_right)

func _click_world_point(glade: Control, point: Vector2) -> void:
	var screen_point := glade.get_viewport().get_canvas_transform() * point
	_pointer_button(glade, screen_point, MOUSE_BUTTON_LEFT, true)
	_pointer_button(glade, screen_point, MOUSE_BUTTON_LEFT, false)

func _zoom_map(glade: Control, point: Vector2, button: MouseButton, count: int) -> void:
	for step in range(count):
		_pointer_button(glade, point, button, true)
		await process_frame

func _drag_map(glade: Control, point: Vector2, delta: Vector2) -> void:
	_pointer_button(glade, point, MOUSE_BUTTON_LEFT, true)
	var motion := InputEventMouseMotion.new()
	motion.position = point + delta
	motion.relative = delta
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	glade.camera.handle_pointer(motion)
	_pointer_button(glade, motion.position, MOUSE_BUTTON_LEFT, false)

func _pointer_button(glade: Control, point: Vector2, button: MouseButton, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.position = point
	event.button_index = button
	event.pressed = pressed
	event.factor = 1.0
	glade.camera.handle_pointer(event)

func _click_control(viewport: Viewport, point: Vector2) -> void:
	var event := InputEventMouseButton.new()
	event.position = point
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	viewport.push_input(event, true)
	event.pressed = false
	viewport.push_input(event, true)

func _press_key(viewport: Viewport, code: Key, shift := false) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.shift_pressed = shift
	event.pressed = true
	viewport.push_input(event, true)
	event.pressed = false
	viewport.push_input(event, true)

func _check_note_history(parent_directory: String) -> void:
	var directory := parent_directory.path_join("note-history")
	DirAccess.make_dir_absolute(directory)
	var glade := preload("res://glade.tscn").instantiate()
	glade.settings_file.directory = directory
	glade.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(glade)
	glade.world.set_inference_available(true)

	_click_world_point(glade, Vector2(175, 211))
	check(glade.note_history.visible, "clicking the letter post opens its history")
	check(glade.note_history_list.get_child(0).text == "No notes have been left at the letter post.",
		"an empty post has a message")
	for control in glade.note_history.find_children("*", "Button", true, false):
		if control.text == "Leave a note":
			control.pressed.emit()
			break
	check(not glade.note_history.visible and glade.note_dialog.visible,
		"the letter post opens the note composer")
	var first := "The ferns are lovely now.\nSee you tomorrow, Himp."
	glade.note_entry.text = first
	glade.note_dialog.confirmed.emit()
	var first_request: Dictionary = glade.world.perception(false)[0]
	check(first_request.mailbox.unread_count == 1 and first_request.offered_actions.has("read"),
		"the first note becomes a fact and offered inference action")
	glade.world.apply_thoughts({"himp": {"thought": "A visitor left a kind note.", "action": "read"}},
		{}, {"himp": first_request})
	for tick in 200:
		if glade.world.notes[0].read:
			break
		glade.world._process(GladeWorld.STEP)
	check(glade.world.notes.size() == 1 and glade.world.notes[0].read,
		"a current inference proposal reads the first note after reaching the post")
	var reply: String = glade.world.notes[0].get("reply", "")
	check(reply.is_empty(), "reading a note does not fabricate a reply")
	# Simulate a reply saved by an earlier build to cover its display and persistence.
	reply = "The ferns have been lovely this week."
	glade.world.notes[0]["reply"] = reply
	check(glade.world.persist(), "save a historical reply")
	while glade.world.minute < GladeWorld.DAY:
		glade.world._process(GladeWorld.STEP)
	var second := "I followed the brook today.\n" + "A pebble\n".repeat(17) + "[Alder shade]"
	glade._open_note()
	glade.note_entry.text = second
	glade.note_dialog.confirmed.emit()
	check(glade.world.notes.size() == 2 and not glade.world.notes[1].read, "the second note is left unread on day two")
	glade.free()

	var reopened := preload("res://glade.tscn").instantiate()
	reopened.settings_file.directory = directory
	reopened.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(reopened)
	check(reopened.world.visits == 2 and int(reopened.brain.settings.mode) == 0,
		"the game reopens the note history offline")
	check(reopened.recent.text.ends_with(second) and reopened.recent.max_lines_visible == 3,
		"the journal still previews the latest note")
	reopened.note_history_button.pressed.emit()
	await process_frame
	await process_frame
	reopened.world.set_inference_available(true)
	var rows: Array[Node] = reopened.note_history_list.get_children()
	check(rows.size() == 2, "history displays both notes after reopening")
	if rows.size() == 2:
		check(rows[0].get_child(0).text == "Day 2 · Unread" and rows[0].get_child(1).text == second,
			"the newest note shows the full text, day two, and unread status")
		check(rows[1].get_child(0).text == "Day 1 · Read by Himp" and rows[1].get_child(1).text == first,
			"the earlier note shows the full text, day one, and Himp's read status")
		check(rows[0].find_children("*", "Label", false, false).size() == 2 and rows[1].get_child_count() == 3
			and rows[1].get_child(2).text.ends_with(reply) and not reply.is_empty(),
			"only the read note displays its saved reply beneath the body")
	var scrollbar: VScrollBar = reopened.note_history_scroll.get_v_scroll_bar()
	check(scrollbar.visible and scrollbar.max_value > scrollbar.page, "long history can be scrolled")
	check(scrollbar.focus_mode == Control.FOCUS_ALL, "the history scrollbar can receive keyboard focus")
	var down := InputEventAction.new()
	down.action = &"ui_down"
	down.pressed = true
	scrollbar.gui_input.emit(down)
	check(scrollbar.value > 0, "older notes can be reached with the down key")
	for tick in GladeWorld.DAY:
		if reopened.world.notes[1].read:
			break
		if tick == 0:
			var himp: GladeResident = reopened.world.cast[0]
			himp.spot = GladeWorld.LANDMARKS.home
			himp.position = himp.spot
			himp.trail.clear()
			himp.intent = "rest"
			himp.goal_activity = "rest"
			himp.goal_target = "home"
			himp.hunger = 24.0
			var second_request: Dictionary = reopened.world.perception(false)[0]
			check(second_request.mailbox.unread_count == 1 and second_request.offered_actions.has("read"),
				"reopened unread mail still offers a post visit")
			reopened.world.apply_thoughts(
				{"himp": {"thought": "Another message is waiting at the post.", "action": "read"}},
				{}, {"himp": second_request})
		reopened.world._process(GladeWorld.STEP)
	check(reopened.note_history_list.get_child(0).get_child(0).text == "Day 2 · Read by Himp",
		"the open history updates when Himp reads a note")
	check(reopened.note_history_list.get_child(0).find_children("*", "Label", false, false).size() == 2,
		"the open history shows the second note without a fabricated reply")
	reopened.note_history.hide()
	reopened.note_history_button.pressed.emit()
	check(reopened.note_history_scroll.scroll_vertical == 0, "reopening the history returns to the newest note")
	reopened.free()

	var journal := GladeJournal.new()
	journal.directory = directory
	var legacy := journal.read("world")
	legacy.notes[0].erase("reply")
	legacy["saved_at"] = Time.get_unix_time_from_system() + 1.0
	check(journal.write("world", legacy), "prepare an older read note with no reply")
	var legacy_glade := preload("res://glade.tscn").instantiate()
	legacy_glade.settings_file.directory = directory
	legacy_glade.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(legacy_glade)
	legacy_glade.note_history_button.pressed.emit()
	var legacy_row: Node = legacy_glade.note_history_list.get_child(1)
	check(legacy_row.get_child(0).text == "Day 1 · Read by Himp" and legacy_row.get_child_count() == 2,
		"older notes still display read status without adding a reply")
	legacy_glade.free()
	for path in DirAccess.get_files_at(directory):
		DirAccess.remove_absolute(directory.path_join(path))
	DirAccess.remove_absolute(directory)

func _check_journal_days(parent_directory: String) -> void:
	var directory := parent_directory.path_join("journal-days")
	DirAccess.make_dir_absolute(directory)
	var journal := GladeJournal.new()
	journal.directory = directory
	var saved := journal.read("world")
	saved.minute = GladeWorld.DAY
	saved.visits = 1
	saved.saved_at = Time.get_unix_time_from_system() + 1.0
	saved.events = [{"minute": GladeWorld.DAY, "text": "Midnight arrival."},
		{"minute": GladeWorld.DAY - 1, "text": "Last light."}]
	for minute in range(GladeWorld.DAY - 2, GladeWorld.DAY - 14, -1):
		saved.events.append({"minute": minute, "text": "An earlier glade moment."})
	check(journal.write("world", saved), "prepare isolated journal entries across midnight")
	var glade := preload("res://glade.tscn").instantiate()
	glade.settings_file.directory = directory
	glade.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(glade)
	await process_frame
	await process_frame
	var rows: Array[Node] = glade.log_list.get_children()
	check(rows.size() >= 5, "journal groups saved entries beneath day headings")
	if rows.size() >= 5:
		check(rows[0].text == "Day 2" and rows[1].text.begins_with("00:00  You returned to the glade.")
			and rows[2].text.begins_with("00:00  Midnight arrival."),
			"midnight entry follows the return entry on the newest glade day")
		check(rows[3].text == "Day 1" and rows[4].text.begins_with("23:59  Last light."),
			"23:59 entry appears under the preceding day")
	var scrollbar: VScrollBar = glade.log_scroll.get_v_scroll_bar()
	check(scrollbar.focus_mode == Control.FOCUS_ALL, "journal scrollbar can receive keyboard focus")
	check(scrollbar.visible and scrollbar.max_value > scrollbar.page,
		"earlier journal entries remain scrollable")
	var down := InputEventAction.new()
	down.action = &"ui_down"
	down.pressed = true
	scrollbar.gui_input.emit(down)
	check(scrollbar.value > 0, "earlier journal entries can be reached with the down key")
	glade.free()
	for path in DirAccess.get_files_at(directory):
		DirAccess.remove_absolute(directory.path_join(path))
	DirAccess.remove_absolute(directory)

func _check_carrot_meal(parent_directory: String) -> void:
	var directory := parent_directory.path_join("carrot-garden")
	DirAccess.make_dir_absolute(directory)
	var world := GladeWorld.new()
	root.add_child(world)
	world.open_world(directory, false)
	var tendings := 0
	var himp := world.cast[0]
	for tick in GladeWorld.DAY:
		var old_growth: int = world.garden_growth_total()
		if world.ready_for_decision(himp):
			_decide(world, 0, "garden")
		world.advance()
		if world.garden_growth_total() > old_growth:
			check(world.garden_growth_total() == old_growth + 1, "one garden tending adds one plot stage")
			tendings += 1
		if world.garden_ready_count() == GladeWorld.GARDEN_PLOT_COUNT:
			break
	check(world.garden_plot_growth == [3, 3, 3], "approved garden tending ripens three independent plots")
	check(tendings == GladeWorld.CARROT_TENDINGS * GladeWorld.GARDEN_PLOT_COUNT,
		"each plot advances through three approved tendings")
	check(world.persist(), "persist the ripe crop")
	world.free()
	var reopened := GladeWorld.new()
	root.add_child(reopened)
	reopened.open_world(directory, false)
	check(reopened.garden_plot_growth == [3, 3, 3], "each ripe plot survives reopening during a stable period")
	himp = reopened.cast[0]
	himp.spot = GladeWorld.LANDMARKS.home
	himp.position = himp.spot
	himp.trail.clear()
	himp.until = reopened.minute - 1
	himp.hunger = 70.0
	var offered: bool = "harvest" in reopened.perception(false)[0].get("offered_actions", [])
	check(offered, "hungry Himp is offered a harvest from the ripe garden")
	check(reopened._can_do(himp, "harvest"), "the model may select a ripe carrot meal")
	var hunger_before := himp.hunger
	_decide(reopened, 0, "harvest")
	var harvest_start := reopened.minute
	var ticks := 0
	while reopened.garden_ready_count() == GladeWorld.GARDEN_PLOT_COUNT and ticks < 200:
		reopened.advance()
		ticks += 1
	check(reopened.garden_plot_growth == [0, 3, 3], "harvesting resets only the selected ripe plot")
	check(himp.hunger < hunger_before, "the carrot meal reduces Himp's hunger")
	var ate_carrot := false
	for entry: Dictionary in reopened.events:
		var text := str(entry.get("text", ""))
		ate_carrot = ate_carrot or (int(entry.get("minute", -1)) >= harvest_start
			and text.contains(" ate ") and text.contains("carrot"))
	check(ate_carrot, "the harvest journal entry records Himp eating a carrot")
	reopened.free()
	for path in DirAccess.get_files_at(directory):
		DirAccess.remove_absolute(directory.path_join(path))
	DirAccess.remove_absolute(directory)
	_check_legacy_carrot_default(parent_directory)
	_check_garden_catchup(parent_directory)

func _check_berry_sharing(parent_directory: String) -> void:
	var directory := parent_directory.path_join("berry-sharing")
	DirAccess.make_dir_absolute(directory)
	var world := GladeWorld.new()
	root.add_child(world)
	world.open_world(directory, false)
	var himp := world.cast[0]
	himp.spot = GladeWorld.LANDMARKS.berries
	himp.intent = "forage"
	world.foods.berries = 3
	world._arrive(himp)
	check(world.foods.berries == 1 and world.has_pocket_berry,
		"Himp eats and packs one berry only when two remain after eating")
	himp.hunger = 70.0
	himp.intent = "forage"
	world.foods.berries = 3
	world._arrive(himp)
	check(world.foods.berries == 1 and world.inventory_count("himp", "packed_berry") == 2,
		"Himp fills his packed-berry stack while spare patch berries remain")
	check(world.persist(), "save Himp's pocketed berry")
	world.free()

	var reopened := GladeWorld.new()
	root.add_child(reopened)
	reopened.open_world(directory, false)
	check(reopened.inventory_count("himp", "packed_berry") == 2,
		"Himp's packed-berry stack survives reopening")
	var himp_again := reopened.cast[0]
	var pip := reopened.cast[1]
	var bramble := reopened.cast[2]
	reopened.last_social = reopened.minute - 120
	for actor in [pip, bramble]:
		actor.intent = "social"
		actor.until = reopened.minute + 36
		actor.trail.clear()
		actor.spot = GladeWorld.LANDMARKS.stump
	var share_count := _count_events(reopened, "Himp shared his saved portion of berries")
	reopened._check_social()
	check(reopened.inventory_count("himp", "packed_berry") == 2
		and _count_events(reopened, "Himp shared his saved portion of berries") == share_count,
		"a stump gathering without Himp does not share his packed berries")

	himp_again.intent = "social"
	himp_again.until = reopened.minute + 36
	himp_again.trail.clear()
	himp_again.spot = GladeWorld.LANDMARKS.stump
	himp_again.hunger = 0.0
	pip.hunger = 64.0
	bramble.hunger = 82.0
	reopened.last_social = reopened.minute - 120
	var berry_meals := int(reopened.meals_eaten.berries)
	reopened._check_social()
	check(reopened.inventory_count("himp", "packed_berry") == 1
		and is_equal_approx(bramble.hunger, 58.0),
		"the eligible meeting shares one berry with its hungriest present neighbor")
	check(is_equal_approx(pip.hunger, 64.0), "the less hungry neighbor keeps their hunger")
	check(bramble.last_item_action == "shared_berries"
		and "I remember Himp sharing berries with me." in reopened.recent_memories(bramble),
		"the recipient remembers Himp's berry sharing as their latest food")
	check(int(reopened.meals_eaten.berries) == berry_meals + 1,
		"sharing counts as a berry meal for the return recap")
	check(_count_events(reopened, "Himp shared his saved portion of berries with Bramble") == share_count + 1,
		"the journal records who received the berry")
	reopened.last_social = reopened.minute - 46
	reopened._check_social()
	check(reopened.inventory_count("himp", "packed_berry") == 0
		and is_equal_approx(pip.hunger, 40.0),
		"a later eligible meeting shares the remaining stack item once")
	check(_count_events(reopened, "Himp shared his saved portion of berries") == share_count + 2
		and int(reopened.meals_eaten.berries) == berry_meals + 2,
		"each packed berry is counted and journaled once")
	reopened.free()

	var legacy_journal := GladeJournal.new()
	legacy_journal.directory = directory
	var old_save := legacy_journal.read("world")
	old_save.erase("has_pocket_berry")
	old_save.erase("resident_inventory")
	old_save.saved_at = Time.get_unix_time_from_system() + 1.0
	check(legacy_journal.write("world", old_save), "prepare an older save without the pocket flag")
	var legacy_world := GladeWorld.new()
	root.add_child(legacy_world)
	legacy_world.open_world(directory, false)
	check(not legacy_world.has_pocket_berry, "older saves default to an empty berry pocket")
	legacy_world.free()
	for path in DirAccess.get_files_at(directory):
		DirAccess.remove_absolute(directory.path_join(path))
	DirAccess.remove_absolute(directory)


func _check_resource_strip(parent_directory: String) -> void:
	var directory := parent_directory.path_join("resource-strip")
	DirAccess.make_dir_absolute(directory)
	var saved_size: Vector2i = root.size
	var scene: PackedScene = load("res://glade.tscn") as PackedScene
	var ui: Node = scene.instantiate()
	var settings: GladeJournal = ui.get("settings_file") as GladeJournal
	settings.directory = directory
	root.size = Vector2i(1200, 760)
	root.add_child(ui)
	await process_frame
	var counts: Label = ui.get("resource_counts") as Label
	var crop: Label = ui.get("resource_crop") as Label
	var info_panel: Control = ui.get("info_panel") as Control
	ui.call("_set_info_visible", true)
	await process_frame
	var ui_world: GladeWorld = ui.get("world") as GladeWorld
	check(counts.text == "Berries: 4  ·  Clover: 4", "resource strip shows the starting berry and clover stores")
	check(crop.text == "Carrots: 0/3 ready · 0/9 grown", "Glade shows unripe garden plots")
	check(counts.is_visible_in_tree() and info_panel.get_global_rect().end.y <= 760.0, "resource strip fits the 1200 × 760 viewport")
	ui.call("_open_resident", 0)
	var inventory_item := ui.get("inventory_item") as Label
	check(inventory_item.text.contains("Slots used: 0 / 2")
		and inventory_item.text.contains("Nothing carried."),
		"Himp starts with an empty inventory")
	ui_world.foods.berries = 2
	ui_world.foods.clover = 1
	ui_world.carrot_growth = GladeWorld.CARROT_TENDINGS
	ui_world.has_pocket_berry = true
	ui_world.changed.emit()
	check(counts.text == "Berries: 2  ·  Clover: 1", "resource strip follows changed food stores")
	check(crop.text == "Carrots: 3/3 ready · 9/9 grown", "Glade shows ripe garden plots")
	check(inventory_item.text.contains("Packed berry   ×1 / 2")
		and inventory_item.text.contains("Use: "),
		"Himp's inventory shows the newly packed berry and its use")
	check(ui_world.persist(), "save resource strip state")
	ui.queue_free()
	await process_frame
	root.size = Vector2i(1600, 900)
	var reopened: Node = scene.instantiate()
	var reopened_settings: GladeJournal = reopened.get("settings_file") as GladeJournal
	reopened_settings.directory = directory
	root.add_child(reopened)
	await process_frame
	var reopened_info: Control = reopened.get("info_panel") as Control
	reopened.call("_set_info_visible", true)
	await process_frame
	var reopened_world: GladeWorld = reopened.get("world") as GladeWorld
	check(reopened_world.foods.berries == 2 and reopened_world.foods.clover == 1
		and reopened_world.carrot_growth == GladeWorld.CARROT_TENDINGS and reopened_world.has_pocket_berry,
		"resource values survive reopening")
	check((reopened.get("resource_crop") as Label).text == "Carrots: 3/3 ready · 9/9 grown",
		"Glade reflects the saved plots")
	check(reopened_info.get_global_rect().end.y <= 900.0, "resource strip fits the 1600 × 900 viewport")
	var reopened_tabs := reopened.get("resident_tabs") as TabContainer
	var reopened_item := reopened.get("inventory_item") as Label
	reopened_tabs.current_tab = reopened_tabs.get_tab_idx_from_control(
		reopened_item.get_parent().get_parent() as Control)
	for index in 3:
		reopened.call("_open_resident", index)
		var expected := "Packed berry   ×1 / 2" if index == 0 else "Nothing carried."
		check(reopened_item.is_visible_in_tree() and reopened_item.text.contains(expected),
			"saved carry state belongs to %s" % reopened_world.cast[index].label)
	reopened.call("_open_resident", 0)
	reopened_world.cast[1].hunger = 50.0
	reopened_world._share_pocket_berry([reopened_world.cast[0], reopened_world.cast[1]])
	reopened_world.changed.emit()
	check(reopened_item.text.contains("Nothing carried.")
		and reopened_item.text.contains("Slots used: 0 / 2"),
		"sharing clears the open inventory")
	reopened.queue_free()
	await process_frame
	root.size = saved_size

func _count_events(world: GladeWorld, phrase: String) -> int:
	var count := 0
	for entry: Dictionary in world.events:
		if str(entry.get("text", "")).contains(phrase):
			count += 1
	return count

func _check_meal_recaps(parent_directory: String) -> void:
	var cases := [
		{"food": "carrot", "actor": "himp", "spot": "garden", "action": "harvest", "phrase": "ate carrots"},
		{"food": "berries", "actor": "bramble", "spot": "berries", "action": "forage", "phrase": "ate berries"},
		{"food": "clover", "actor": "pip", "spot": "clover", "action": "graze", "phrase": "ate clover"}
	]
	for meal: Dictionary in cases:
		var kind: String = meal.food
		var directory := parent_directory.path_join("meal-recap-" + kind)
		DirAccess.make_dir_absolute(directory)
		var setup := GladeWorld.new()
		root.add_child(setup)
		setup.open_world(directory, false)
		check(setup.persist(), "prepare %s recap save" % kind)
		setup.free()
		var journal := GladeJournal.new()
		journal.directory = directory
		var saved := journal.read("world")
		saved.saved_at = Time.get_unix_time_from_system() - GladeWorld.STEP * 2.0
		if kind == "carrot":
			saved.erase("garden_lifecycle")
			saved.garden_plots = [GladeWorld.CARROT_TENDINGS, GladeWorld.CARROT_TENDINGS,
				GladeWorld.CARROT_TENDINGS]
		else:
			saved.foods[kind] = 1
		var actor: Dictionary = saved.actors[meal.actor]
		actor.hunger = 100.0
		actor.x = GladeWorld.LANDMARKS[meal.spot].x
		actor.y = GladeWorld.LANDMARKS[meal.spot].y
		actor.intent = meal.action
		actor.trail = [[actor.x, actor.y]]
		actor.until = int(saved.minute) - 1
		check(journal.write("world", saved), "prepare hungry resident for %s" % kind)
		var returned := GladeWorld.new()
		root.add_child(returned)
		returned.open_world(directory, false)
		var recap: String = returned.events[0].text
		check(recap.contains(meal.phrase), "return recap names the %s meal that happened" % kind)
		returned.free()
		for path in DirAccess.get_files_at(directory):
			DirAccess.remove_absolute(directory.path_join(path))
		DirAccess.remove_absolute(directory)

	var quiet_directory := parent_directory.path_join("meal-recap-quiet")
	DirAccess.make_dir_absolute(quiet_directory)
	var setup := GladeWorld.new()
	root.add_child(setup)
	setup.open_world(quiet_directory, false)
	check(setup.persist(), "prepare quiet recap save")
	setup.free()
	var quiet_journal := GladeJournal.new()
	quiet_journal.directory = quiet_directory
	var quiet_saved := quiet_journal.read("world")
	quiet_saved.saved_at = Time.get_unix_time_from_system() - GladeWorld.STEP * 2.0
	quiet_saved.foods = {"berries": 0, "clover": 0}
	quiet_saved.forage_patches = {"berries": {"stock": 0, "last_regrowth_minute": quiet_saved.minute},
		"clover": {"stock": 0, "last_regrowth_minute": quiet_saved.minute}}
	quiet_saved.carrot_growth = 0
	for state: Dictionary in quiet_saved.actors.values():
		state.hunger = 0.0
	# The old label is historical save text and must stay as written.
	quiet_saved.events = [
		{"text": "Pip ate clover.", "minute": quiet_saved.minute},
		{"text": "Bramble ate berries.", "minute": quiet_saved.minute},
		{"text": "Himp harvested and ate a carrot.", "minute": quiet_saved.minute}
	]
	check(quiet_journal.write("world", quiet_saved), "prepare prior meals without catch-up meals")
	var quiet_return := GladeWorld.new()
	root.add_child(quiet_return)
	quiet_return.open_world(quiet_directory, false)
	var quiet_recap: String = quiet_return.events[0].text
	check(not quiet_recap.contains("ate carrots") and not quiet_recap.contains("ate berries")
		and not quiet_recap.contains("ate clover"), "previous meals stay out of a quiet return recap: " + quiet_recap)
	quiet_return.free()
	for path in DirAccess.get_files_at(quiet_directory):
		DirAccess.remove_absolute(quiet_directory.path_join(path))
	DirAccess.remove_absolute(quiet_directory)

func _check_legacy_carrot_default(parent_directory: String) -> void:
	var directory := parent_directory.path_join("carrot-legacy")
	DirAccess.make_dir_absolute(directory)
	var world := GladeWorld.new()
	root.add_child(world)
	world.open_world(directory, false)
	world.garden_plot_growth = [2, 1, 0]
	check(world.persist(), "prepare a save with a growing crop")
	world.free()
	var current_world := GladeWorld.new()
	root.add_child(current_world)
	current_world.open_world(directory, false)
	check(current_world.garden_plot_growth == [2, 1, 0], "save and reopen retains each plot's separate growth")
	current_world.free()
	var journal := GladeJournal.new()
	journal.directory = directory
	var saved := journal.read("world")
	saved.erase("carrot_growth")
	saved.erase("garden_plots")
	saved.erase("garden_lifecycle")
	check(journal.write("world", saved), "prepare a save from before crop growth")
	var legacy_world := GladeWorld.new()
	root.add_child(legacy_world)
	legacy_world.open_world(directory, false)
	check(legacy_world.garden_plot_growth == [0, 0, 0], "older saves restore with unripe independent plots")
	legacy_world.free()
	for path in DirAccess.get_files_at(directory):
		DirAccess.remove_absolute(directory.path_join(path))
	DirAccess.remove_absolute(directory)
	_check_legacy_carrot_migration(parent_directory)

func _check_legacy_carrot_migration(parent_directory: String) -> void:
	var directory := parent_directory.path_join("carrot-legacy-growth")
	DirAccess.make_dir_absolute(directory)
	var journal := GladeJournal.new()
	journal.directory = directory
	check(journal.write("world", {"minute": GladeWorld.START, "carrot_growth": 2,
		"saved_at": Time.get_unix_time_from_system()}), "prepare a legacy save with crop progress")
	var legacy_world := GladeWorld.new()
	root.add_child(legacy_world)
	legacy_world.open_world(directory, false)
	check(legacy_world.garden_plot_growth == [2, 0, 0], "legacy shared crop progress migrates to one plot")
	legacy_world.free()
	for path in DirAccess.get_files_at(directory):
		DirAccess.remove_absolute(directory.path_join(path))
	DirAccess.remove_absolute(directory)

func _check_garden_catchup(parent_directory: String) -> void:
	var directory := parent_directory.path_join("garden-catchup")
	DirAccess.make_dir_absolute(directory)
	var world := GladeWorld.new()
	root.add_child(world)
	world.open_world(directory, false)
	world.minute = 8 * 60
	world.garden_plot_growth = [1, 0, 0]
	var himp := world.cast[0]
	himp.spot = GladeWorld.LANDMARKS.garden
	himp.intent = "garden"
	himp.trail.assign([GladeWorld.LANDMARKS.garden])
	himp.until = world.minute - 1
	himp.hunger = 0.0
	world._catch_up(Time.get_unix_time_from_system() - GladeWorld.STEP * 10.0)
	check(world.garden_plot_growth == [1, 1, 0], "bounded catch-up advances only the plot Himp tended")
	world.free()
	for path in DirAccess.get_files_at(directory):
		DirAccess.remove_absolute(directory.path_join(path))
	DirAccess.remove_absolute(directory)

func _check_terrain(world: GladeWorld) -> void:
	var grass := world.get_node_or_null("Terrain/Grass") as TileMapLayer
	var trails := world.get_node_or_null("Terrain/Trails") as TileMapLayer
	var brook := world.get_node_or_null("Terrain/Brook") as TileMapLayer
	var forest := world.get_node_or_null("Terrain/Forest") as TileMapLayer
	var landmarks := world.get_node_or_null("Terrain/Landmarks") as TileMapLayer
	var cues := world.get_node_or_null("Terrain/LandmarkState") as TileMapLayer
	if [grass, trails, brook, forest, landmarks, cues].has(null):
		check(false, "the playable world uses tile layers for terrain, landmarks, and landmark state")
		return
	check(grass.tile_set.tile_size == Vector2i(32, 32), "terrain uses the 32 × 32 grid")
	var stump_world_cell := Vector2i(7, 5)
	var stump_atlas_cell := Vector2i(0, 6)
	var stump_source := landmarks.tile_set.get_source(0) as TileSetAtlasSource
	check(landmarks.get_cell_source_id(stump_world_cell) == 0
		and landmarks.get_cell_atlas_coords(stump_world_cell) == stump_atlas_cell
		and stump_source != null
		and stump_source.get_tile_size_in_atlas(stump_atlas_cell) == Vector2i.ONE,
		"the GNOME-111 meeting stump keeps its confirmed 1 × 1 atlas footprint")
	var bounds: Rect2i = GladeWorld.GLADE_TERRAIN.BOUNDS
	check(grass.get_used_rect() == bounds and grass.get_used_cells().size() == bounds.get_area(),
		"grass covers the expanded forest without gaps")
	var old_growth := world.get_node("Terrain/OldGrowth") as TileMapLayer
	var floor_details := world.get_node("Terrain/ForestFloor") as TileMapLayer
	var canopy := world.get_node("Terrain/CanopyLight") as Sprite2D
	var prop_feedback := world.get_node("Terrain/PropFeedback") as GladePropFeedback
	var extracted_tree_cells := 0
	for prop in prop_feedback.props:
		if prop.kind == &"tree":
			extracted_tree_cells += 9
	check(forest.get_used_cells().size() > 50 and old_growth.get_used_cells().size() + extracted_tree_cells > 90
		and floor_details.get_used_cells().size() > 30, "evergreens, old-growth trees and understory populate the world")
	check(canopy.position == GladeWorld.GLADE_TERRAIN.WORLD_BOUNDS.position
		and canopy.texture.get_size() * canopy.scale == GladeWorld.GLADE_TERRAIN.WORLD_BOUNDS.size,
		"canopy lighting covers the playable map")
	check(world.get_node_or_null("Terrain/RegionPalettes") == null,
		"terrain regions use authored ground tiles without translucent overlay polygons")
	var ground_samples := {
		Vector2i(-12, 5): Vector2i(4, 7), Vector2i(8, -6): Vector2i(8, 11),
		Vector2i(10, 13): Vector2i(8, 11), Vector2i(18, 13): Vector2i(4, 7),
		Vector2i(48, -7): Vector2i(8, 11),
	}
	var regional_ground := true
	for cell: Vector2i in ground_samples:
		var atlas_x := grass.get_cell_atlas_coords(cell).x
		var range_x: Vector2i = ground_samples[cell]
		if atlas_x < range_x.x or atlas_x > range_x.y:
			regional_ground = false
	check(regional_ground, "deep forest, birch, flower opening and marsh use their authored grass palettes")
	for tile: Vector2i in [Vector2i(-14, 3), Vector2i(12, -3), Vector2i(10, 15), Vector2i(18, 13)]:
		var target := Vector2(tile * 32) + Vector2.ONE * 16.0
		check(world.map_grid.get_point_path(world._cell(GladeWorld.LANDMARKS.home), world._cell(target)).size() > 1,
			"the route network reaches region tile %s" % tile)
	var paths_clear := true
	for layer in [old_growth, floor_details]:
		for cell: Vector2i in layer.get_used_cells():
			if trails.get_cell_source_id(cell) >= 0 or brook.get_cell_source_id(cell) >= 0 or landmarks.get_cell_source_id(cell) >= 0:
				paths_clear = false
	check(paths_clear, "old growth and understory keep trails, water and landmarks clear")
	var planted_tree_types := {}
	for cell: Vector2i in old_growth.get_used_cells_by_id(1):
		var atlas_cell := old_growth.get_cell_atlas_coords(cell)
		if atlas_cell.x % 3 == 0 and atlas_cell.y % 3 == 0:
			planted_tree_types[atlas_cell] = true
	for prop in prop_feedback.props:
		if prop.kind != &"tree":
			continue
		var sprite := prop.sprite as Sprite2D
		var atlas_texture := sprite.texture as AtlasTexture
		var atlas_cell := Vector2i((atlas_texture.region.position / 32.0).round())
		if atlas_cell.x % 3 == 0 and atlas_cell.y % 3 == 0:
			planted_tree_types[atlas_cell] = true
	check(planted_tree_types.size() == 7 and floor_details.get_used_cells_by_id(1).size() > 15,
		"all seven local tree and snag types and the generated understory are placed")
	for landmark: String in ["home", "garden", "post", "brook"]:
		var cell := trails.local_to_map(GladeWorld.LANDMARKS[landmark])
		check(trails.get_cell_tile_data(cell) != null, "trail reaches the " + landmark)
	check(trails.get_cell_tile_data(Vector2i(-6, 7)) != null
		and trails.get_cell_tile_data(Vector2i(2, 14)) != null, "trails extend into the new forest")
	check(brook.get_cell_tile_data(Vector2i(18, -2)) != null
		and brook.get_cell_tile_data(Vector2i(13, 14)) != null, "the brook reaches both new shores")
	var hut := world.get_node("HimpHut") as Sprite2D
	check(hut.region_rect == Rect2(0, 96, 96, 96)
		and landmarks.get_cell_source_id(Vector2i(3, 1)) < 0, "the foreground hut replaces its 3 × 3 tile group")
	var lantern := hut.get_node("Lantern") as Sprite2D
	check(lantern.global_position == Vector2(160, 96)
		and cues.get_cell_source_id(Vector2i(5, 3)) < 0, "the lantern sprite follows the foreground hut")
	world.terrain.update_landmarks(false, 1, 2, true)
	world.garden_plot_growth = [3, 0, 3]
	world.terrain.update_garden_plots([3, 0, 3])
	check(cues.get_cell_atlas_coords(Vector2i(7, 2)) == Vector2i(0, 7), "ripe garden uses a tile cue")
	check(cues.get_cell_source_id(Vector2i(7, 3)) < 0 and cues.get_cell_atlas_coords(Vector2i(8, 3)) == Vector2i(2, 7),
		"each ripe plot shows its own cue")
	check(cues.get_cell_atlas_coords(Vector2i(8, 6)) == Vector2i(3, 7)
		and cues.get_cell_source_id(Vector2i(9, 6)) < 0, "one berry shows on the correct bush")
	check(cues.get_cell_atlas_coords(Vector2i(3, 6)) == Vector2i(8, 7), "clover tiles reflect the stored food count")
	check(cues.get_cell_atlas_coords(Vector2i(5, 6)) == Vector2i(11, 7), "unread note has a mailbox tile cue")
	world._refresh_decor()
	check(cues.get_cell_source_id(Vector2i(7, 2)) >= 0 and cues.get_cell_source_id(Vector2i(8, 3)) >= 0
		and cues.get_cell_source_id(Vector2i(5, 6)) < 0,
		"normal decor refresh preserves only plots that remain ripe and clears the note cue")

func _check_east_bridge(parent_directory: String) -> void:
	var directory := parent_directory.path_join("east-bridge")
	DirAccess.make_dir_absolute(directory)
	var world := GladeWorld.new()
	root.add_child(world)
	world.open_world(directory, false)
	var trails := world.get_node("Terrain/Trails") as TileMapLayer
	var brook := world.get_node("Terrain/Brook") as TileMapLayer
	check(world.get_node_or_null("Terrain/BridgeAndLookout") != null,
		"the tiled brook crossing and lookout are drawn in the terrain")
	for cell: Vector2i in [Vector2i(10, 6), Vector2i(11, 6), Vector2i(12, 6), Vector2i(16, 6)]:
		check(trails.get_cell_tile_data(cell) != null, "the east trail reaches tile %s" % cell)
	check(brook.get_cell_source_id(Vector2i(11, 6)) < 0, "the bridge replaces only its brook tile")
	check(world.map_grid.get_point_path(world._cell(world.cast[0].spot), world._cell(GladeWorld.LANDMARKS.lookout)).size() > 1,
		"the lookout is reachable through the single bridge crossing")
	check(world.map_grid.is_point_solid(world._cell(Vector2(368, 176))),
		"the brook remains impassable beside the bridge")
	var visitor := world.cast[0]
	world._choose(visitor, "lookout")
	for step in _route_tick_budget(visitor.spot, visitor.trail):
		world.advance()
	check(visitor.spot == GladeWorld.LANDMARKS.lookout and visitor.trail.is_empty(),
		"an offline resident crosses the bridge and reaches the lookout")
	world._choose(visitor, "rest")
	for step in _route_tick_budget(visitor.spot, visitor.trail):
		world.advance()
	check(visitor.spot == GladeWorld.LANDMARKS.home and visitor.trail.is_empty(),
		"the resident returns to the glade over the same bridge")
	visitor.spot = GladeWorld.LANDMARKS.lookout
	check(world.persist(), "save a resident at the far-bank lookout")
	world.free()
	var reopened := GladeWorld.new()
	root.add_child(reopened)
	reopened.open_world(directory, false)
	check(reopened.cast[0].spot == GladeWorld.LANDMARKS.lookout,
		"an older world save reopens with its resident coordinates unchanged")
	reopened.free()
	for path in DirAccess.get_files_at(directory):
		DirAccess.remove_absolute(directory.path_join(path))
	DirAccess.remove_absolute(directory)


func _check_pond(parent_directory: String) -> void:
	var directory := parent_directory.path_join("pond")
	DirAccess.make_dir_absolute(directory)
	var world := GladeWorld.new()
	root.add_child(world)
	world.open_world(directory, false)
	var trails := world.get_node("Terrain/Trails") as TileMapLayer
	var pond := world.get_node("Terrain/Pond") as Sprite2D
	check(trails.get_cell_tile_data(Vector2i(16, 6)) != null
		and trails.get_cell_tile_data(Vector2i(21, 4)) != null, "pond trail joins the existing far-bank route")
	var pond_shape := GladeWorld.GLADE_TERRAIN.POND
	check(pond.texture != null and pond.texture.get_size() == Vector2(pond_shape.ART_BOUNDS.size)
		and pond_shape.OUTLINE.size() > 4 and pond_shape.ART_BOUNDS.size.x > 192,
		"the expanded, irregular pixel pond is visible beside the trail")
	var shore := Vector2(688, 144)
	var path := world.map_grid.get_point_path(world._cell(world.cast[0].spot), world._cell(shore))
	check(path.size() > 1, "pond shore is reachable in the offline path grid")
	check(world.map_grid.is_point_solid(world._cell(Vector2(736, 80))), "pond water blocks resident movement")
	var resident := world.cast[0]
	resident.trail.assign(Array(path).slice(1))
	resident.intent = "rest"
	for step in _route_tick_budget(resident.spot, resident.trail):
		world.advance()
	check(resident.spot == shore and resident.trail.is_empty(), "resident walks from the glade to the pond shore offline")
	resident.trail.clear()
	check(world.persist(), "save a resident at the pond shore")
	world.free()
	var reopened := GladeWorld.new()
	root.add_child(reopened)
	reopened.open_world(directory, false)
	check(reopened.cast[0].spot == shore, "pond shore save reopens with the resident position intact")
	check(not reopened.map_grid.get_point_path(reopened._cell(GladeWorld.LANDMARKS.home), reopened._cell(GladeWorld.LANDMARKS.lookout)).is_empty(),
		"existing glade to lookout route still works after expansion")
	reopened.free()
	for path_name in DirAccess.get_files_at(directory):
		DirAccess.remove_absolute(directory.path_join(path_name))
	DirAccess.remove_absolute(directory)

func _check_broader_cast(parent_directory: String) -> void:
	var directory := parent_directory.path_join("broader-cast")
	DirAccess.make_dir_absolute(directory)
	var world := GladeWorld.new()
	root.add_child(world)
	world.open_world(directory, false)
	var moss := world.cast[3]
	check(moss.id == "moss" and moss.species == "frog" and moss.spot == GladeWorld.LANDMARKS.marsh,
		"Moss is a frog resident with a saved marsh home")
	world.minute = 12 * 60
	moss.hunger = 60.0
	check(world._can_do(moss, "forage_insects"),
		"the frog follows a species-specific insect-foraging routine")
	world._choose(moss, "forage_insects")
	check(moss.hunger < 10.0 and _count_events(world, "Moss caught an insect in the fern marsh") == 1,
		"offline frog foraging satisfies hunger and records the interaction")
	for existing: GladeResident in world.cast.slice(0, 3):
		existing.until = world.minute + 10000
	world.minute = 14 * 60
	var context: Dictionary = world.perception(false)[3]
	var offered_goals: Array = context.offered_goals
	var pond_goal_offered := false
	for goal: Dictionary in offered_goals:
		if goal.get("activity") == "play" and goal.get("target") == "pond_shore":
			pond_goal_offered = true
	check(pond_goal_offered and "pond_play" in context.offered_actions,
		"offline model context offers an explicit play-at-pond goal")
	world._interactive = true
	world.apply_thoughts({"moss": {"thought": "The pond has bright ripples.", "action": "pond_play"}},
		{"moss": context.offered_actions})
	check(moss.goal_activity == "play" and moss.goal_target == "pond_shore" and not moss.trail.is_empty(),
		"a validated recreation goal routes the frog to its named target")
	world.advance()
	moss.step_visual(GladeWorld.STEP)
	check(moss.thought_bubble.visible and moss.thought_bubble.get_parent() == moss
		and not world.cast[0].thought_bubble.visible,
		"a fresh goal bubble follows the moving resident who thought it")
	while not moss.trail.is_empty():
		world.advance()
	check(moss.spot == GladeWorld.LANDMARKS.pond_shore
		and _count_events(world, "Moss played beside the pond") == 1,
		"Moss completes the offline recreation goal at the pond")
	check(world.persist(), "save new resident coordinates")
	world.free()
	var reopened := GladeWorld.new()
	root.add_child(reopened)
	reopened.open_world(directory, false)
	check(reopened.cast[3].spot == GladeWorld.LANDMARKS.pond_shore
		and reopened.cast[3].goal_activity == "play" and reopened.cast[3].goal_target == "pond_shore",
		"the new resident and named recreation goal survive reopening")
	var legacy := reopened.journal.read("world")
	legacy.actors.erase("moss")
	check(reopened.journal.write("world", legacy), "prepare a pre-frog world save")
	reopened.free()
	var old_save := GladeWorld.new()
	root.add_child(old_save)
	old_save.open_world(directory, false)
	check(old_save.cast[3].spot == GladeWorld.LANDMARKS.marsh,
		"pre-frog saves reopen with Moss at his default marsh home")
	old_save.free()
	for path_name in DirAccess.get_files_at(directory):
		DirAccess.remove_absolute(directory.path_join(path_name))
	DirAccess.remove_absolute(directory)

func _check_thought_history(parent_directory: String) -> void:
	var directory := parent_directory.path_join("thought-history")
	DirAccess.make_dir_absolute(directory)
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1200, 760)
	root.add_child(viewport)
	var glade := preload("res://glade.tscn").instantiate()
	glade.settings_file.directory = directory
	viewport.add_child(glade)
	await process_frame
	glade.world._interactive = false
	var resident: GladeResident = glade.world.cast[0]
	glade.world._set_thought(resident, "A silver moth drifted over the pond.")
	glade._refresh()
	check(resident.thought_history.size() == 1 and not resident.thought_bubble.visible,
		"thought history records offline thoughts without showing a load-time bubble")
	glade.world._interactive = true
	glade.world._set_thought(resident, "The moth settled on a lily leaf.")
	glade._refresh()
	var history_count: int = resident.thought_history.size()
	for refresh_index in 4:
		glade._refresh()
	check(resident.thought_bubble.visible and resident.thought_history.size() == history_count,
		"a fresh thought shows one bubble and UI refreshes do not add history")
	check(glade.thought_history_label.text.contains("A silver moth drifted"),
		"the Thoughts panel shows prior thoughts newest first")
	check(glade.world.persist(), "save recent thought history")
	await create_timer(3.2).timeout
	check(not resident.thought_bubble.visible, "thought bubbles fade after a short display")
	glade.queue_free()
	viewport.queue_free()
	await process_frame
	var reopened := GladeWorld.new()
	root.add_child(reopened)
	reopened.open_world(directory, false)
	check(reopened.cast[0].thought_history == ["The moth settled on a lily leaf.", "A silver moth drifted over the pond."],
		"thought history persists across reopening in newest-first order")
	check(not reopened.cast[0].thought_bubble.visible, "reopening does not replay an old bubble")
	reopened._interactive = true
	reopened._catching_up = true
	reopened._set_thought(reopened.cast[0], "A moth passed during the night.")
	check(not reopened.cast[0].thought_bubble.visible, "catch-up thoughts do not display old bubbles")
	reopened._catching_up = false
	var saved := reopened.journal.read("world")
	var actor_saves: Dictionary = saved.actors
	var saved_actor: Dictionary = actor_saves.himp
	saved_actor.erase("thought_history")
	actor_saves.himp = saved_actor
	saved.actors = actor_saves
	check(reopened.journal.write("world", saved), "prepare an older save without thought history")
	reopened.free()
	var legacy := GladeWorld.new()
	root.add_child(legacy)
	legacy.open_world(directory, false)
	check(legacy.cast[0].thought == "The moth settled on a lily leaf." and legacy.cast[0].thought_history.is_empty(),
		"older saves keep their current thought and start with empty history")
	check(legacy.perception(false)[0].recent_thoughts == ["The moth settled on a lily leaf."],
		"a legacy current thought is available to the model")
	var himp: GladeResident = legacy.cast[0]
	for i in range(12):
		legacy._set_thought(himp, "Observation %d." % i)
	himp.relationships["pip"] = 2
	himp.last_companion_id = legacy.cast[1].id
	himp.last_item_action = "forage"
	var context: Dictionary = legacy.perception(false)[0]
	check(context.recent_thoughts.size() == 10 and context.recent_thoughts.front() == "Observation 2."
		and context.recent_thoughts.back() == "Observation 11.", "prompt context has the ten most recent thoughts in order")
	check(context.character.voice != legacy.cast[1].thought_voice() and context.mood == himp.mood_cue()
		and context.relationships == [{"id": "pip", "resident": "Fluffy", "familiarity": 2}]
		and context.character.personality.Chattiness == 4
		and context.needs.hunger == roundi(himp.hunger)
		and not str(context.region).is_empty(),
		"prompt context includes identity, personality, needs, location and real bonds")
	check(context.recent_events.has("Sat with %s at the meeting stump." % legacy.cast[1].label)
		and context.recent_events.has("I remember how sweet the berries were last time."),
		"recent event context contains factual companion and food memories")
	var owl: OwlResident
	for actor: GladeResident in legacy.cast:
		if actor is OwlResident:
			owl = actor as OwlResident
			break
	owl.spot = owl.nest
	owl.position = owl.nest
	owl.intent = "den"
	owl.until = legacy.minute + 10
	owl.goal_activity = "den"
	owl.goal_target = "deep_forest_nest"
	owl.trail.clear()
	var owl_context: Dictionary = legacy.perception(false).filter(
		func(entry: Dictionary) -> bool: return entry.id == "owl")[0]
	check(owl_context.character.home == "deep forest nest"
		and owl_context.location.place == "deep forest nest"
		and owl_context.activity == "Resting in the deep forest nest"
		and "deep forest nest" in owl_context.nearby.places
		and owl_context.offered_goals == [{"activity": "den", "target": "deep_forest_nest"}],
		"owl canon, current location and offered target agree on the deep forest nest")
	var thought_brain := GladeBrain.new()
	var thought_entries: Array[Dictionary] = [context]
	var prompt: Array[Dictionary] = thought_brain._prompt_context(thought_entries, 2)
	var prompt_world: Dictionary = prompt[0].world_context
	check(prompt[0].character.personality.Chattiness == 4
		and prompt[0].character.voice == context.character.voice
		and prompt_world.recent_thoughts.order == "oldest_to_newest"
		and prompt_world.recent_thoughts.timestamps_available == false
		and prompt_world.recent_thoughts.items == context.recent_thoughts
		and prompt_world.recent_events == context.recent_events
		and prompt_world.needs == context.needs,
		"model prompt separates stable canon from dynamic context and labels truthful chronology")
	thought_brain.free()
	var requests := {"himp": context}
	legacy.apply_thoughts({"himp": {"thought": "OBSERVATION 2!"}}, {}, requests)
	check(himp.thought == "Observation 11.", "an older repeated thought does not replace the current thought")
	var response := {"himp": {"thought": "I should see how the soil is doing. ".repeat(7).strip_edges()}}
	legacy.set_manual_weather((legacy.weather_cycle.weather_type + 1) % 3)
	legacy.apply_thoughts(response, {}, requests)
	check(himp.thought == "Observation 11.", "a proposal from before the weather changed is discarded")
	legacy.apply_thoughts(response, {}, {"himp": legacy.perception(false)[0]})
	check(himp.thought == response.himp.thought and himp.thought.length() > 150
		and himp.thought.length() <= 320, "a current thought varies naturally within the broad storage limit")
	himp.hunger = 24.0
	var needs_request := {"himp": legacy.perception(false)[0]}
	himp.hunger = 25.0
	legacy.apply_thoughts({"himp": {"thought": "I am getting peckish."}}, {}, needs_request)
	check(himp.thought == "I am getting peckish.",
		"a hunger level change during inference still allows the model thought")
	var relationship_request := {"himp": legacy.perception(false)[0]}
	var thought_before_relationship_change := himp.thought
	himp.relationships["pip"] = 3
	legacy.apply_thoughts({"himp": {"thought": "Pip and I are close."}}, {}, relationship_request)
	check(himp.thought == thought_before_relationship_change,
		"a reply is rejected when a supplied relationship changes during inference")
	check(legacy.persist(), "save the full ten-thought history")
	var history := himp.thought_history.duplicate()
	legacy.free()
	var longer_history := GladeWorld.new()
	root.add_child(longer_history)
	longer_history.open_world(directory, false)
	check(longer_history.cast[0].thought_history == history, "all ten recent thoughts survive reopening")
	longer_history.free()
	for path_name in DirAccess.get_files_at(directory):
		DirAccess.remove_absolute(directory.path_join(path_name))
	DirAccess.remove_absolute(directory)

func _model(brain: GladeBrain, world: GladeWorld, url: String, model: String) -> void:
	brain.configure({"mode":1, "url":url, "model":model}, "")
	if not brain.request_thoughts(world.perception(false)):
		check(false, "chat request starts")
		return
	check(not brain.request_thoughts(world.perception(false)), "in-flight requests cannot overlap")
	var reply: Array = await brain.finished
	check(reply[1] == "Model connected", "valid model response: " + str(reply[1]))
	var thoughts: Dictionary = reply[0]
	world.apply_thoughts(thoughts, {})
	for actor in world.cast:
		var entry: Variant = thoughts.get(actor.id)
		if not entry is Dictionary or not entry.get("thought") is String:
			check(false, "batched model thought is missing for " + actor.label)
			continue
		var expected: String = entry.thought.strip_edges().replace("\r\n", " ") \
			.replace("\n", " ").replace("\r", " ").left(320).strip_edges()
		check(not expected.is_empty() and actor.thought == expected, "batched model thought is usable for " + actor.label)

func _check_brook_ambience(parent_directory: String) -> void:
	var directory := parent_directory.path_join("brook-settings")
	DirAccess.make_dir_absolute(directory)
	var journal := GladeJournal.new()
	journal.directory = directory
	check(journal.write("settings", {"mode": 0, "url": GladeBrain.DEFAULTS.url,
		"model": "", "interval": 77, "share_note": false}),
		"prepare a legacy settings record without a brook preference")
	var glade := preload("res://glade.tscn").instantiate()
	glade.settings_file.directory = directory
	root.add_child(glade)
	glade.world.set_process(false)
	check(not glade.brook_ambience_enabled and not glade.brook_audio.playing,
		"legacy settings keep brook ambience silent")
	var settings_button: Button
	for candidate: Node in glade.find_children("*", "Button", true, false):
		var button := candidate as Button
		if button.text == "Settings":
			settings_button = button
			break
	check(settings_button != null, "the playable scene exposes its Settings entry point")
	if settings_button != null:
		settings_button.pressed.emit()
	glade.settings_panel.brook_ambience_field.button_pressed = true
	glade.settings_panel.dialog.confirmed.emit()
	check(glade.brook_ambience_enabled and glade.brook_audio.playing,
		"saving Settings enables brook ambience")
	check(int(glade.brain.settings.mode) == 0, "brook ambience leaves offline model mode unchanged")
	check(not glade.brain.settings.has("brook_ambience"),
		"brook preference stays out of model configuration")
	var saved: Dictionary = glade.settings_file.read("settings")
	check(bool(saved.get("brook_ambience", false)) and int(saved.mode) == 0
		and int(saved.interval) == 77 and not bool(saved.get("share_note", true)),
		"brook preference saves alongside existing offline preferences")
	# Let the audio mixer consume the start and stop commands before freeing the player.
	await create_timer(0.1).timeout
	glade.brook_audio.stop()
	await create_timer(0.1).timeout
	glade.free()
	var reopened := preload("res://glade.tscn").instantiate()
	reopened.settings_file.directory = directory
	root.add_child(reopened)
	reopened.world.set_process(false)
	check(reopened.brook_ambience_enabled and reopened.brook_audio.playing
		and int(reopened.brain.settings.mode) == 0,
		"offline reopen restores the enabled brook preference")
	await create_timer(0.1).timeout
	reopened.settings_panel.open()
	reopened.settings_panel.brook_ambience_field.button_pressed = false
	reopened.settings_panel.dialog.confirmed.emit()
	check(not reopened.brook_audio.playing and int(reopened.brain.settings.mode) == 0,
		"disabling brook ambience stops playback without changing model mode")
	check(not bool(reopened.settings_file.read("settings").get("brook_ambience", true)),
		"disabling brook ambience persists through Settings")
	await create_timer(0.1).timeout
	reopened.free()
	for path in DirAccess.get_files_at(directory):
		DirAccess.remove_absolute(directory.path_join(path))
	DirAccess.remove_absolute(directory)

func _route_tick_budget(start: Vector2, route: Array) -> int:
	var distance := 0.0
	var previous := start
	for point: Vector2 in route:
		distance += previous.distance_to(point)
		previous = point
	return ceili(distance / GladeResident.PATH_NODE_SPACING)

func _decide(world: GladeWorld, resident_index: int, action: String) -> void:
	var request := world.perception(false)[resident_index]
	var resident_id: String = request.id
	var outcomes: Array[Dictionary] = []
	world.apply_thoughts({resident_id: {"action": action, "thought": ""}}, {},
		{resident_id: request}, outcomes)
	check(outcomes.size() == 1 and outcomes[0].get("action") == action,
		"%s accepts the offered %s decision" % [resident_id, action])

func check(ok: bool, message: String) -> void:
	if ok:
		print("PASS ", message)
	else:
		failures += 1
		push_error("FAIL " + message)
