extends SceneTree

const LEDGER := preload("res://scripts/world_history_ledger.gd")
const WORLD := preload("res://scripts/world.gd")
const JOURNAL := preload("res://scripts/journal.gd")

var checks := 0
var failed := 0

func _initialize() -> void:
	await process_frame
	_check_schema_cap_and_restore()
	await _check_world_save_and_legacy_default()
	print("World history ledger smoke: %d passed, %d failed" % [checks - failed, failed])
	quit(1 if failed > 0 else 0)

func _check_schema_cap_and_restore() -> void:
	var ledger: WorldHistoryLedger = LEDGER.new()
	_check(ledger.append_record("rain:himp:5", "rain_memory", 5,
		["himp", "pip"], "Brook", "drizzle", 1), "valid factual record is accepted")
	_check(not ledger.append_record("rain:himp:5", "rain_memory", 5,
		["himp", "pip"], "Brook", "drizzle", 1), "idempotency key suppresses repeat record")
	_check(not ledger.append_record("bad key", "rain_memory", 5), "invalid key syntax is rejected")
	_check(not ledger.append_record("story", "free_text", 5), "non-factual prose kind is rejected")
	_check(not ledger.append_record("unknown", "rain_memory", 5, ["stranger"]),
		"unknown residents are rejected")
	_check(not ledger.append_record("duplicate", "stump_meeting", 5, ["himp", "himp"]),
		"duplicate participants are rejected")
	_check(not ledger.append_record("too-many", "resident_milestone", 5,
		["himp", "pip", "bramble", "moss", "ripple", "owl", "scratchy", "wolfy", "rowan", "himp"]),
		"participant count is bounded")
	_check(not ledger.append_record("negative", "resident_milestone", -1),
		"negative day is rejected")
	_check(not ledger.append_record("long-region", "resident_milestone", 5, [], "x".repeat(65)),
		"oversized region field is rejected")
	_check(ledger.append_record("flower:pip:2", "flower_stewardship_stage", 8,
		["pip"], "Flower Opening", "stage", 3), "second structured record is accepted")
	var captured: Array[Dictionary] = ledger.capture_state()
	_check(captured.size() == 2 and captured[0].key == "rain:himp:5"
		and captured[1].key == "flower:pip:2", "capture preserves insertion order and factual schema")
	var malformed: Array[Dictionary] = [
		{"key": "valid", "kind": "shared_path_stage", "day": 7, "resident_ids": ["himp", "bramble"]},
		{"key": "valid", "kind": "garden_harvest", "day": 8},
		{"key": "bad value", "kind": "garden_harvest", "day": 8},
		{"key": "bad day", "kind": "garden_harvest", "day": 8.5},
		{"key": "bad person", "kind": "garden_harvest", "day": 8, "resident_ids": ["ghost"]},
		{"key": "prose", "kind": "region_discovery", "day": 8}
	]
	var restored := ledger.restore_state(malformed)
	_check(restored.size() == 1 and restored[0].key == "valid"
		and restored[0].resident_ids == ["bramble", "himp"],
		"restore validates records, sorts participant IDs, and suppresses duplicate keys")
	var over_cap: Array[Dictionary] = []
	for index in LEDGER.MAX_RECORDS + 4:
		over_cap.append({"key": "milestone:%d" % index, "kind": "resident_milestone",
			"day": index, "resident_ids": ["himp"]})
	var capped := ledger.restore_state(over_cap)
	_check(capped.size() == LEDGER.MAX_RECORDS and capped[0].key == "milestone:4"
		and capped.back().key == "milestone:%d" % (LEDGER.MAX_RECORDS + 3),
		"restore keeps the newest bounded records in stable order")
	_check(ledger.restore_state(null).is_empty(), "malformed and legacy absent state defaults empty")

func _check_world_save_and_legacy_default() -> void:
	var directory := "user://world-history-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var world: GladeWorld = WORLD.new()
	root.add_child(world)
	world.open_world(directory, false)
	_check(world.world_history_ledger.append_record("meeting:pair:himp:pip:day4",
		"stump_meeting", 4, ["pip", "himp"], "Meeting Stump"),
		"world history accepts structured event through owned ledger")
	_check(world.persist(), "world saves additive history field")
	var saved: Dictionary = world.journal.read("world")
	_check(saved.get("world_history", []).size() == 1,
		"saved world contains the separate world-history field")
	var reopened: GladeWorld = WORLD.new()
	root.add_child(reopened)
	reopened.open_world(directory, false)
	_check(reopened.world_history_ledger.records.size() == 1
		and reopened.world_history_ledger.records[0].key == "meeting:pair:himp:pip:day4",
		"reopen restores history records")
	_check(not reopened.world_history_ledger.append_record("meeting:pair:himp:pip:day4",
		"stump_meeting", 4, ["himp", "pip"], "Meeting Stump"),
		"reopen preserves idempotency keys")
	var journal := JOURNAL.new()
	journal.directory = directory
	_check(journal.write("world", {"minute": 6 * WORLD.DAY, "visits": 1}),
		"write legacy world save without history")
	var legacy: GladeWorld = WORLD.new()
	root.add_child(legacy)
	legacy.open_world(directory, false)
	_check(legacy.world_history_ledger.records.is_empty(),
		"legacy world save restores with empty history")
	legacy.free()
	reopened.free()
	world.free()
	var absolute_directory := ProjectSettings.globalize_path(directory)
	for file_name: String in DirAccess.get_files_at(directory):
		DirAccess.remove_absolute(absolute_directory.path_join(file_name))
	DirAccess.remove_absolute(absolute_directory)

func _check(condition: bool, label: String) -> void:
	checks += 1
	if condition:
		print("PASS ", label)
	else:
		failed += 1
		push_error("FAIL " + label)
