extends SceneTree

const GLADE := preload("res://glade.tscn")
const JOURNAL := preload("res://scripts/journal.gd")
const WORLD := preload("res://scripts/world.gd")
const DAY := 1440
const PRIVATE_NOTE := "VISITOR-PRIVATE-SENTINEL-6813"
const GRUM_MEMORY := "Completed the shared path project with Fluffy at the forest path on Day 6."
const PIP_MEMORY := "Completed the shared path project with Grum at the forest path on Day 6."

var passed := 0
var failed := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	await _check_completion_memory()
	await _check_catch_up_completion()
	print("Shared path completion memory checks: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)

func _check_completion_memory() -> void:
	var directory := "user://shared-path-completion-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var world := WORLD.new()
	root.add_child(world)
	world.open_world(directory, false)
	world.minute = 5 * DAY + 600
	world.shared_path_project = _stage_two_project(4)
	world.last_social = world.minute - 46
	world.notes = [{"text": PRIVATE_NOTE, "minute": world.minute - 30, "read": true}]
	var grum: GladeResident = world._conversation_resident("grum")
	var pip: GladeResident = world._conversation_resident("pip")
	var bramble: GladeResident = world._conversation_resident("bramble")
	for actor: GladeResident in world.cast:
		actor.trail.clear()
		actor.until = world.minute + 1000
		actor.intent = "forage"
		actor.spot = GladeWorld.LANDMARKS.home
		actor.position = actor.spot
	grum.intent = "social"
	pip.intent = "social"
	grum.spot = GladeWorld.LANDMARKS.stump
	pip.spot = GladeWorld.LANDMARKS.stump
	grum.position = grum.spot
	pip.position = pip.spot
	_check(world.recent_memories(grum).filter(func(memory: String) -> bool:
		return memory.begins_with("Completed the shared path project")) .is_empty(),
		"stage two provides no project completion memory")
	world._check_social()
	_check(world.shared_path_project.stage == 3 and world.shared_path_project.completion_day == 5,
		"the real partner meeting completes stage three and stores its glade day")
	var grum_memories := world.recent_memories(grum)
	var pip_memories := world.recent_memories(pip)
	var bramble_memories := world.recent_memories(bramble)
	_check(grum_memories.count(GRUM_MEMORY) == 1 and pip_memories.count(PIP_MEMORY) == 1,
		"each saved partner receives one factual location/day memory from their perspective")
	_check(bramble_memories.filter(func(memory: String) -> bool:
		return memory.begins_with("Completed the shared path project")).is_empty(),
		"a nonparticipant receives no project completion memory")
	for index in 4:
		_check(world.recent_memories(grum).count(GRUM_MEMORY) == 1
			and world.recent_memories(pip).count(PIP_MEMORY) == 1,
			"re-reading Journals does not duplicate project memories (%d)" % index)
	_check(not str(grum_memories).contains(PRIVATE_NOTE) and not str(pip_memories).contains(PRIVATE_NOTE),
		"project memories never include the private visitor note")
	var private_contexts: Array[Dictionary] = world.perception(false)
	var private_grum := _context_for(private_contexts, "grum")
	var private_pip := _context_for(private_contexts, "pip")
	_check(_context_has_memory(private_grum, GRUM_MEMORY)
		and _context_has_memory(private_pip, PIP_MEMORY)
		and not private_grum.has("visitor_note")
		and not private_pip.has("visitor_note"),
		"both partners receive only their project fact in private-note-disabled context")
	var opted_in_contexts: Array[Dictionary] = world.perception(true)
	_check(_context_for(opted_in_contexts, "alder").get("visitor_note", "") == PRIVATE_NOTE
		and not _context_for(opted_in_contexts, "grum").has("visitor_note")
		and not _context_for(opted_in_contexts, "pip").has("visitor_note"),
		"project memory keeps the existing addressee-only explicit note opt-in boundary")
	_check(world.persist(), "save the completed project and its completion day")

	var reopened := WORLD.new()
	root.add_child(reopened)
	reopened.open_world(directory, false)
	_check(reopened.shared_path_project.completion_day == 5
		and reopened.recent_memories(reopened._conversation_resident("grum")).count(GRUM_MEMORY) == 1
		and reopened.recent_memories(reopened._conversation_resident("pip")).count(PIP_MEMORY) == 1,
		"save and reopen preserve one completion memory for each partner")
	_check(reopened.recent_memories(reopened._conversation_resident("bramble")).filter(func(memory: String) -> bool:
		return memory.begins_with("Completed the shared path project")).is_empty(),
		"save and reopen still withhold the memory from nonparticipants")

	var legacy_complete := reopened.shared_path_project.duplicate(true)
	legacy_complete.erase("completion_day")
	reopened.shared_path_project = reopened.shared_path_project_system.restore_state(
		legacy_complete, ["grum", "pip", "bramble", "moss", "ripple"])
	_check(reopened.shared_path_project.get("completion_day", -1) == -1
		and reopened.recent_memories(reopened._conversation_resident("grum")).filter(func(memory: String) -> bool:
			return memory.begins_with("Completed the shared path project")).is_empty(),
		"legacy stage-three records without a completion day do not gain retroactive memories")
	reopened.shared_path_project = reopened.shared_path_project_system.restore_state(
		{}, ["grum", "pip", "bramble", "moss", "ripple"])
	_check(reopened.shared_path_project.is_empty()
		and reopened.recent_memories(reopened._conversation_resident("grum")).filter(func(memory: String) -> bool:
			return memory.begins_with("Completed the shared path project")).is_empty(),
		"legacy saves without a project restore with no completion memory")

	var glade := GLADE.instantiate() as Control
	glade.settings_file.directory = directory
	glade.process_mode = Node.PROCESS_MODE_DISABLED
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1200, 760)
	root.add_child(viewport)
	viewport.add_child(glade)
	await process_frame
	glade.world._interactive = false
	glade.portrait_buttons[glade.world.cast.find(glade.world._conversation_resident("grum"))].pressed.emit()
	glade.resident_tabs.current_tab = 2
	var first_ui_memory: String = glade.memory_text.text
	glade._refresh()
	glade._refresh()
	_check(first_ui_memory.contains(GRUM_MEMORY) and glade.memory_text.text == first_ui_memory
		and not glade.memory_text.text.contains(PRIVATE_NOTE),
		"Journal refresh shows the factual memory once and never adds the private note")
	glade.portrait_buttons[glade.world.cast.find(glade.world._conversation_resident("pip"))].pressed.emit()
	glade.resident_tabs.current_tab = 2
	_check(glade.memory_text.text.contains(PIP_MEMORY),
		"the second partner's Journal shows its perspective-correct completion memory")

	glade.queue_free()
	await process_frame
	viewport.queue_free()
	await process_frame
	reopened.free()
	world.free()
	for file_name in DirAccess.get_files_at(directory):
		DirAccess.remove_absolute(directory.path_join(file_name))
	DirAccess.remove_absolute(directory)

func _check_catch_up_completion() -> void:
	var directory := "user://shared-path-catch-up-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var world := WORLD.new()
	root.add_child(world)
	world.open_world(directory, false)
	world.minute = 4 * DAY + 600
	world.shared_path_project = _stage_two_project(3)
	world.last_social = world.minute - 46
	for actor: GladeResident in world.cast:
		actor.trail.clear()
		actor.until = world.minute + 1000
		actor.intent = "forage"
		actor.spot = GladeWorld.LANDMARKS.home
		actor.position = actor.spot
	world._conversation_resident("grum").intent = "social"
	world._conversation_resident("pip").intent = "social"
	world._conversation_resident("grum").spot = GladeWorld.LANDMARKS.stump
	world._conversation_resident("pip").spot = GladeWorld.LANDMARKS.stump
	world._conversation_resident("grum").position = world._conversation_resident("grum").spot
	world._conversation_resident("pip").position = world._conversation_resident("pip").spot
	_check(world.persist(), "save a stage-two project with both partners ready to meet")
	var age_journal := JOURNAL.new()
	age_journal.directory = directory
	var aged_save: Dictionary = age_journal.read("world")
	aged_save["saved_at"] = Time.get_unix_time_from_system() - WORLD.STEP * 4.1
	_check(age_journal.write("world", aged_save), "age the save for a bounded catch-up")

	var returned := WORLD.new()
	root.add_child(returned)
	returned.open_world(directory, false)
	_check(returned.shared_path_project.stage == 3
		and returned.shared_path_project.completion_day == 4,
		"catch-up records the completion day at the real meeting transition")
	_check(returned.recent_memories(returned._conversation_resident("grum")).count(
		"Completed the shared path project with Fluffy at the forest path on Day 5.") == 1
		and returned.recent_memories(returned._conversation_resident("pip")).count(
		"Completed the shared path project with Grum at the forest path on Day 5.") == 1,
		"catch-up completion exposes exactly one factual memory to each partner")
	var repeated_return := WORLD.new()
	root.add_child(repeated_return)
	repeated_return.open_world(directory, false)
	_check(repeated_return.shared_path_project.completion_day == 4
		and repeated_return.recent_memories(repeated_return._conversation_resident("grum")).filter(func(memory: String) -> bool:
			return memory.begins_with("Completed the shared path project")).size() == 1,
		"replaying the same aged save does not duplicate its completion memory")
	_check(returned.persist(), "persist the catch-up completion")
	var after_catch_up := WORLD.new()
	root.add_child(after_catch_up)
	after_catch_up.open_world(directory, false)
	_check(after_catch_up.shared_path_project.completion_day == 4
		and after_catch_up.recent_memories(after_catch_up._conversation_resident("grum")).filter(func(memory: String) -> bool:
			return memory.begins_with("Completed the shared path project")).size() == 1,
		"saving and reopening a catch-up completion keeps one stable completion day and memory")

	world.free()
	returned.free()
	repeated_return.free()
	after_catch_up.free()
	for file_name in DirAccess.get_files_at(directory):
		DirAccess.remove_absolute(directory.path_join(file_name))
	DirAccess.remove_absolute(directory)

func _stage_two_project(last_progress_day: int) -> Dictionary:
	return {"pair": ["grum", "pip"], "first_meeting_day": 1,
		"start_day": 2, "last_progress_day": last_progress_day,
		"stage": 2, "completion_day": -1}

func _context_for(contexts: Array[Dictionary], resident_id: String) -> Dictionary:
	for context: Dictionary in contexts:
		if context.get("id") == resident_id:
			return context
	return {}

func _context_has_memory(context: Dictionary, memory: String) -> bool:
	var memories: Variant = context.get("recent_events", [])
	return memories is Array and memories.has(memory)

func _check(condition: bool, label: String) -> void:
	if condition:
		passed += 1
		print("PASS ", label)
	else:
		failed += 1
		push_error("FAIL " + label)
