extends SceneTree

const WORLD := preload("res://scripts/world.gd")
const DAY := 1440
const NOTE_SENTINEL := "private note body must stay outside world history"

var checks := 0
var failed := 0

func _initialize() -> void:
	await process_frame
	await _run_source_checks()
	print("World history sources smoke: %d passed, %d failed" % [checks - failed, failed])
	quit(1 if failed > 0 else 0)

func _run_source_checks() -> void:
	var directory := "user://world-history-sources-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var world: GladeWorld = WORLD.new()
	root.add_child(world)
	world.open_world(directory, false)
	world.set_process(false)
	var initial_events: Array = world.events.duplicate(true)
	var note_one := NOTE_SENTINEL + " A"
	var note_two := NOTE_SENTINEL + " B"
	_check(world.leave_note(note_one) and world.leave_note(note_two),
		"valid visitor notes still submit through the normal note path")
	var note_records := _records_of_kind(world, "visitor_note_submission")
	_check(note_records.size() == 2
		and note_records[0].subject_id == "letter_post"
		and note_records[0].day == int(world.minute / DAY)
		and note_records[0].key != note_records[1].key,
		"note submissions record distinct day/sequence metadata at the letter post")
	_check(not _history_text(world).contains(NOTE_SENTINEL)
		and not _history_has_content_fields(world),
		"permanent history contains no visitor note body or prose fields")
	_check(world.notes.size() == 2 and world.notes[0].text == note_one
		and world.notes[1].text == note_two,
		"note content remains only in the existing private note records")
	_check(world.events.size() == initial_events.size() + 2,
		"the existing generic note event flow remains intact")
	_check(world.visitor_note_sequence == 2,
		"the text-free note metadata sequence advances and persists")

	var note_count_before_failure := world.notes.size()
	var note_history_before_failure := world.world_history_ledger.capture_state()
	var note_events_before_failure := world.events.duplicate(true)
	var note_sequence_before_failure := world.visitor_note_sequence
	var valid_directory := world.journal.directory
	var blocked_path := _create_blocking_file()
	world.journal.directory = blocked_path
	_check(not world.leave_note("save should fail"), "a failed note save is rejected")
	_check(world.notes.size() == note_count_before_failure
		and world.world_history_ledger.records == note_history_before_failure
		and world.events == note_events_before_failure
		and world.visitor_note_sequence == note_sequence_before_failure,
		"failed note save rolls back body, event, history metadata, and sequence")
	world.journal.directory = valid_directory

	world.minute = 5 * DAY + 600
	var hazel: GladeResident = _resident(world, "hazel")
	var pip: GladeResident = _resident(world, "pip")
	_check(hazel != null and pip != null, "the stump-meeting residents exist")
	for actor: GladeResident in [hazel, pip]:
		actor.spot = WORLD.LANDMARKS.stump
		actor.position = actor.spot
		actor.intent = "social"
		actor.until = world.minute + 36
		actor.trail.clear()
	world.shared_path_project = {"pair": ["hazel", "pip"], "first_meeting_day": 1,
		"start_day": 2, "last_progress_day": 4, "stage": 2, "completion_day": -1}
	world.last_social = -120
	world._check_social()
	var completion_records := _records_of_kind(world, "shared_path_completion")
	_check(world.shared_path_project.stage == 3
		and world.shared_path_project.completion_day == 5
		and completion_records.size() == 1,
		"the real stage-two-to-three meeting records one factual project completion")
	_check(completion_records[0].resident_ids == ["hazel", "pip"]
		and completion_records[0].day == 5
		and completion_records[0].subject_id == "forest_path"
		and completion_records[0].value == 3,
		"completion metadata preserves the saved pair, day, project subject, and stage")
	world.last_social = -120
	world._check_social()
	_check(_records_of_kind(world, "shared_path_completion").size() == 1,
		"later stump meetings do not replay project completion history")

	_check(world.world_history_ledger.append_record("visitor_acorn:placed", "visitor_acorn_placed",
		int(world.minute / DAY), [], "", "visitor_acorn"),
		"the ledger still accepts a legacy visitor acorn record so older saves load")
	var records_before_save: Array[Dictionary] = world.world_history_ledger.capture_state()
	_check(world.persist(), "all source types save through the world schema")
	var saved: Dictionary = world.journal.read("world")
	_check(_saved_history_matches(saved.get("world_history", []), records_before_save)
		and int(saved.get("visitor_note_sequence", -1)) == 2
		and not saved.has("visitor_acorn_move_sequence") and not saved.has("has_visitor_acorn"),
		"save stores text-free history records and source idempotency sequences")
	world.free()
	var reopened: GladeWorld = WORLD.new()
	root.add_child(reopened)
	reopened.open_world(directory, false)
	_check(reopened.world_history_ledger.records == records_before_save
		and reopened.visitor_note_sequence == 2,
		"notes and completion history survive reopening")
	_check(not _history_text(reopened).contains(NOTE_SENTINEL)
		and reopened.notes.size() == 2 and reopened.notes[0].text == note_one,
		"reopened history remains private while the existing note store remains intact")

	var legacy := reopened.journal.read("world")
	legacy.erase("world_history")
	legacy.erase("visitor_note_sequence")
	_check(reopened.journal.write("world", legacy), "write legacy source save without history metadata")
	reopened.free()
	var migrated: GladeWorld = WORLD.new()
	root.add_child(migrated)
	migrated.open_world(directory, false)
	_check(migrated.world_history_ledger.records.is_empty()
		and migrated.visitor_note_sequence == migrated.notes.size(),
		"legacy source saves default safely without permanent history metadata")
	migrated.free()
	await process_frame
	var absolute_directory := ProjectSettings.globalize_path(directory)
	for file_name: String in DirAccess.get_files_at(directory):
		DirAccess.remove_absolute(absolute_directory.path_join(file_name))
	DirAccess.remove_absolute(absolute_directory)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(blocked_path))

func _resident(world: GladeWorld, resident_id: String) -> GladeResident:
	for actor: GladeResident in world.cast:
		if actor.id == resident_id:
			return actor
	return null

func _records_of_kind(world: GladeWorld, kind: String) -> Array[Dictionary]:
	var selected: Array[Dictionary] = []
	for record: Dictionary in world.world_history_ledger.records:
		if record.get("kind") == kind:
			selected.append(record)
	return selected

func _history_text(world: GladeWorld) -> String:
	return JSON.stringify(world.world_history_ledger.records)

func _history_has_content_fields(world: GladeWorld) -> bool:
	for record: Dictionary in world.world_history_ledger.records:
		if record.has("text") or record.has("note") or record.has("body") or record.has("message"):
			return true
	return false

func _saved_history_matches(saved_value: Variant, expected: Array[Dictionary]) -> bool:
	if not saved_value is Array or saved_value.size() != expected.size():
		return false
	for index in expected.size():
		var actual: Variant = saved_value[index]
		var wanted: Dictionary = expected[index]
		if not actual is Dictionary:
			return false
		for key: String in ["key", "kind", "resident_ids", "region", "subject_id"]:
			if actual.get(key) != wanted.get(key):
				return false
		for key: String in ["day", "value"]:
			if int(actual.get(key, -999)) != int(wanted.get(key, -998)):
				return false
	return true

func _create_blocking_file() -> String:
	var path := "user://world-history-save-blocker-%d" % Time.get_ticks_usec()
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file != null:
		file.store_string("block directory creation")
		file.close()
	return path

func _check(condition: bool, label: String) -> void:
	checks += 1
	if condition:
		print("PASS ", label)
	else:
		failed += 1
		push_error("FAIL " + label)
