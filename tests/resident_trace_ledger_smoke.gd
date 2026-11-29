extends SceneTree

const WORLD := preload("res://scripts/world.gd")
const LEDGER := preload("res://scripts/resident_trace_ledger.gd")

var checks := 0
var failed := 0

func _initialize() -> void:
	await process_frame
	_check_ledger_rules()
	await _check_world_actions_and_save()
	await _check_catchup_and_legacy()
	print("Resident trace ledger smoke: %d passed, %d failed" % [checks - failed, failed])
	quit(1 if failed > 0 else 0)

func _check_ledger_rules() -> void:
	var ledger: ResidentTraceLedger = LEDGER.new()
	check(ledger.record("forage", "hazel", Vector2(288, 216), 500),
		"a valid factual trace is recorded")
	check(not ledger.record("social", "hazel", Vector2.ZERO, 501)
		and not ledger.record("forage", "", Vector2.ZERO, 501),
		"unsupported actions and empty identities are rejected")
	var world_state := {"food": 4, "hunger": 24.0, "route": [Vector2(8, 0)], "bond": 2}
	var untouched := world_state.duplicate(true)
	ledger.record("garden", "hazel", Vector2(240, 120), 501)
	check(world_state == untouched,
		"recording a trace has no reference to or effect on gameplay state")
	ledger.traces.clear()
	for index in LEDGER.MAX_TRACES + 5:
		ledger.record("forage", "hazel", Vector2(index, 0), 1000 + index)
	check(ledger.traces.size() == LEDGER.MAX_TRACES
		and int(ledger.traces[0].minute) == 1005,
		"the ledger keeps a deterministic capped history, dropping oldest traces")
	ledger.prune(1000 + LEDGER.MAX_TRACES + 5 + LEDGER.MAX_AGE_MINUTES + 1)
	check(ledger.traces.is_empty(), "traces expire after the configured glade-time window")
	ledger.record("den", "bramble", Vector2(88, 160), 7000)
	ledger.prune(6500)
	check(ledger.traces.size() == 1,
		"a backward world-clock adjustment does not expire a future-dated trace")
	var corrupt: Array = [
		{"action": "forage", "resident_id": "hazel", "location": [1, 2], "minute": 10},
		{"action": "social", "resident_id": "hazel", "location": [1, 2], "minute": 10},
		{"action": "den", "resident_id": "unknown", "location": [1, 2], "minute": 10},
		{"action": "den", "resident_id": "bramble", "location": [INF, 2], "minute": 10},
		{"action": "den", "resident_id": "bramble", "location": [1, 2], "minute": "10"},
	]
	var ids: Array[String] = ["hazel", "bramble"]
	ledger.restore_state(corrupt, ids, 10)
	check(ledger.traces.size() == 1 and ledger.traces[0].resident_id == "hazel",
		"restore validates action, resident, location, and minute fields")
	ledger.restore_state(null, ids, 10)
	check(ledger.traces.is_empty(), "missing legacy trace data restores to an empty ledger")

func _check_world_actions_and_save() -> void:
	var directory := _directory("resident-trace-actions")
	var world := _open_world(directory)
	var himp: GladeResident = world._conversation_resident("hazel")
	var pip: GladeResident = world._conversation_resident("pip")
	var bramble: GladeResident = world._conversation_resident("bramble")
	var moss: GladeResident = world._conversation_resident("moss")
	var owl: GladeResident = world.get_node("Sable")
	world.minute = 4000
	himp.intent = "forage"
	himp.spot = WORLD.LANDMARKS.berries
	himp.hunger = 60.0
	world.foods.berries = 4
	world._arrive(himp)
	check(world.resident_trace_ledger.traces.back().action == "forage"
		and world.resident_trace_ledger.traces.back().location == [288.0, 216.0]
		and world.foods.berries == 3 and himp.hunger == 2.0,
		"successful berry foraging records its location alongside the existing meal")
	pip.intent = "graze"
	pip.spot = WORLD.LANDMARKS.clover
	pip.hunger = 60.0
	world.foods.clover = 4
	# A full sprig stack keeps Pip from tucking away a second portion, so only the meal is taken.
	world.try_add_inventory_item("pip", "clover_sprig", 2)
	world._arrive(pip)
	check(world.resident_trace_ledger.traces.back().action == "graze"
		and world.resident_trace_ledger.traces.back().location == [112.0, 224.0]
		and world.foods.clover == 3 and pip.hunger == 2.0,
		"successful clover grazing records its location with existing stock behavior")
	moss.intent = "forage_insects"
	moss.spot = WORLD.LANDMARKS.marsh
	moss.hunger = 60.0
	world._arrive(moss)
	check(world.resident_trace_ledger.traces.back().action == "forage_insects"
		and world.resident_trace_ledger.traces.back().resident_id == "moss"
		and moss.hunger == 2.0,
		"Moss's successful insect catch records a trace")
	# Hazel keeps her household's homestead garden (underhill).
	var garden_spot: Vector2 = world.homestead_gardens.tend_spot("underhill")
	var lifecycle: GardenLifecycle = world.homestead_gardens.lifecycle("underhill")
	lifecycle.beds["bed_0"] = {"state": "growing", "growth_stage": 1, "crop_id": "carrot"}
	himp.intent = "garden"
	himp.spot = garden_spot
	world._arrive(himp)
	check(world.resident_trace_ledger.traces.back().action == "garden"
		and world.resident_trace_ledger.traces.back().resident_id == "hazel",
		"successful homestead garden tending records its garden location")
	lifecycle.beds["bed_0"] = {"state": "ripe", "growth_stage": 3, "crop_id": "carrot"}
	himp.intent = "harvest"
	himp.spot = garden_spot
	himp.hunger = 60.0
	world._arrive(himp)
	check(world.resident_trace_ledger.traces.back().action == "harvest"
		and world.homestead_gardens.ready_count("underhill") == 0
		and world.meals_eaten.carrot == 1 and himp.hunger == 2.0,
		"successful carrot harvest records a trace and keeps the existing meal")
	bramble.intent = "den"
	bramble.spot = WORLD.LANDMARKS.den
	world._arrive(bramble)
	check(world.resident_trace_ledger.traces.back().action == "den"
		and world.resident_trace_ledger.traces.back().resident_id == "bramble",
		"successful resident den rest records its den location")
	owl.intent = "den"
	owl.spot = owl.nest
	world._arrive(owl)
	check(world.resident_trace_ledger.traces.back().action == "nest"
		and world.resident_trace_ledger.traces.back().location == [owl.nest.x, owl.nest.y],
		"Sable's den completion is recorded as a nest trace at the nest")
	var success_count := world.resident_trace_ledger.traces.size()
	world.resident_trace_ledger.traces.clear()
	world.foods.berries = 0
	himp.intent = "forage"
	himp.spot = WORLD.LANDMARKS.berries
	world._arrive(himp)
	check(world.resident_trace_ledger.traces.is_empty(),
		"an empty berry patch creates no trace")
	himp.intent = "garden"
	himp.spot = WORLD.LANDMARKS.home
	world._arrive(himp)
	check(world.resident_trace_ledger.traces.is_empty(),
		"a garden action away from the garden creates no trace")
	himp.intent = "harvest"
	himp.hunger = 60.0
	himp.spot = garden_spot
	lifecycle.beds["bed_0"] = {"state": "growing", "growth_stage": 1, "crop_id": "carrot"}
	world._arrive(himp)
	check(world.resident_trace_ledger.traces.is_empty(),
		"a harvest with no ripe crop creates no trace")
	check(success_count == 7, "only the seven requested successful action kinds were traced")
	world.resident_trace_ledger.traces.clear()
	world.resident_trace_ledger.record("forage", "hazel", WORLD.LANDMARKS.berries, world.minute)
	check(world.persist(), "successful-action traces serialize in the world save")
	var stored: Dictionary = world.journal.read("world")
	check(stored.get("resident_traces", []).size() == 1,
		"save stores the factual trace ledger")
	world.free()
	var reopened := _open_world(directory)
	check(reopened.resident_trace_ledger.traces.size() == 1
		and reopened.resident_trace_ledger.traces[0].resident_id == "hazel"
		and reopened.resident_trace_ledger.traces[0].location == [288.0, 216.0],
		"resident traces survive save and reopen")
	reopened.free()
	await _cleanup(directory)

func _check_catchup_and_legacy() -> void:
	var directory := _directory("resident-trace-catchup")
	var world := _open_world(directory)
	world.minute = 4 * WORLD.DAY
	world.resident_trace_ledger.record("garden", "hazel", WORLD.LANDMARKS.garden,
		world.minute - LEDGER.MAX_AGE_MINUTES)
	check(world.persist(), "an aged trace fixture saves before catch-up")
	var save: Dictionary = world.journal.read("world")
	save.saved_at = Time.get_unix_time_from_system() - WORLD.STEP * (WORLD.DAY + 20)
	check(world.journal.write("world", save), "test ages the saved trace fixture")
	world.free()
	var reopened := _open_world(directory)
	check(reopened.minute == 5 * WORLD.DAY,
		"trace aging follows bounded one-day world catch-up")
	check(not _has_seed_trace(reopened.resident_trace_ledger.traces),
		"expired trace is pruned during catch-up")
	reopened.free()
	await _cleanup(directory)
	var legacy_directory := _directory("resident-trace-legacy")
	var legacy_world := _open_world(legacy_directory)
	check(legacy_world.persist(), "test initializes a complete pre-trace save")
	var legacy_save: Dictionary = legacy_world.journal.read("world")
	legacy_save.erase("resident_traces")
	check(legacy_world.journal.write("world", legacy_save),
		"test writes a legacy save without trace data")
	legacy_world.free()
	var migrated := _open_world(legacy_directory)
	check(migrated.resident_trace_ledger.traces.is_empty(),
		"legacy saves without trace data restore safely empty")
	migrated.free()
	await _cleanup(legacy_directory)

func _has_seed_trace(traces: Array[Dictionary]) -> bool:
	for trace: Dictionary in traces:
		if trace.get("action") == "garden" and trace.get("minute") == 4 * WORLD.DAY - LEDGER.MAX_AGE_MINUTES:
			return true
	return false

func _directory(label: String) -> String:
	var directory := "user://%s-%d" % [label, Time.get_ticks_usec()]
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	return directory

func _open_world(directory: String) -> GladeWorld:
	var world: GladeWorld = WORLD.new()
	root.add_child(world)
	world.open_world(directory, false)
	return world

func _cleanup(directory: String) -> void:
	await process_frame
	var absolute_directory := ProjectSettings.globalize_path(directory)
	for file: String in DirAccess.get_files_at(directory):
		DirAccess.remove_absolute(absolute_directory.path_join(file))
	DirAccess.remove_absolute(absolute_directory)

func check(condition: bool, label: String) -> void:
	checks += 1
	if condition:
		print("PASS ", label)
	else:
		failed += 1
		push_error("FAIL " + label)
