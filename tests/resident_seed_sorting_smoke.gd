extends SceneTree

const WORLD := preload("res://scripts/world.gd")
const TERRAIN := preload("res://scripts/glade_terrain.gd")
const HISTORY_KIND := "garden_seed_sorting"
const CATCH_UP_TICKS := 14

var checks := 0
var failed := 0

func _initialize() -> void:
	await process_frame
	await _check_inference_selected_result_and_save()
	await _check_action_validation()
	await _check_autumn_seed_context()
	await _check_catch_up_matches_normal_play()
	print("Resident seed sorting smoke: %d passed, %d failed" % [checks - failed, failed])
	quit(1 if failed > 0 else 0)

func _check_inference_selected_result_and_save() -> void:
	var directory := _directory("resident-seed-sort-save")
	var world := _open_world(directory)
	var himp: GladeResident = world._conversation_resident("marigold")
	_place_at_garden(himp)
	world.minute = 12 * 60
	himp.hunger = 20.0
	var context := _resident_context(world, "marigold")
	var offered: Array = context.get("offered_actions", [])
	_check(offered.has("sort_seeds"),
		"the inference request offers seed sorting only for a nearby, eligible empty bed")
	_check(context.get("garden_seed_sorting", {}) == {
		"bed": "bed_0", "crop": "carrot", "state": "empty; seeds unsorted"},
		"action-specific context names the exact empty bed and season-valid crop")
	_check(context.get("offered_goals", []).has({"activity": "sort_seeds", "target": "burrowes_garden"}),
		"the offered action resolves to the garden target without changing the generic prompt")
	var minute_before := world.minute
	var hunger_before := himp.hunger
	var food_before: Dictionary = world.foods.duplicate(true)
	var growth_before: Array[int] = world.homestead_gardens.lifecycle("burrowes").growth_stages()
	world.apply_thoughts({"marigold": {"thought": "I can sort these carrot seeds first.",
		"action": "sort_seeds"}}, {"marigold": offered})
	var bed: Dictionary = world.homestead_gardens.lifecycle("burrowes").beds.bed_0
	_check(himp.intent == "sort_seeds" and bed.state == "seed_sorted"
		and bed.crop_id == "carrot",
		"an inference-selected action sorts one season-appropriate empty bed on arrival")
	_check(world.minute == minute_before and is_equal_approx(himp.hunger, hunger_before)
		and world.foods == food_before and world.homestead_gardens.lifecycle("burrowes").growth_stages() == growth_before,
		"sorting changes neither clock, needs, food, nor crop growth")
	_check(_has_event(world, "Marigold sorted carrot seeds for garden bed 1."),
		"successful sorting writes one factual Chronicle event")
	_check(world.world_history_ledger.records.size() == 1
		and world.world_history_ledger.records[0].kind == HISTORY_KIND
		and world.world_history_ledger.records[0].resident_ids == ["marigold"]
		and world.world_history_ledger.records[0].subject_id == "carrot"
		and world.world_history_ledger.records[0].value == 1,
		"successful sorting writes a structured, resident-sourced Journal record")
	var seed_cell: Vector2i = world.homestead_gardens.bed_cells("burrowes")[0]
	_check(world.terrain.state_tiles.get_cell_source_id(seed_cell) == 1
		and world.terrain.state_tiles.get_cell_atlas_coords(seed_cell)
			== TERRAIN.GARDEN_SEED_TRAY_ATLAS,
		"the selected empty bed visibly displays the existing seed-tray tile")
	_check(world.persist(), "sorted seeds save through the existing garden lifecycle field")
	var saved: Dictionary = world.journal.read("world")
	_check(saved.get("homestead_gardens", {}).get("gardens", {}).get("burrowes", {}).get("lifecycle", {}).get("beds", {}).get("bed_0", {}).get("state", "")
		== "seed_sorted", "save stores the sorted-bed state without a new parallel save field")
	world.free()
	var reopened := _open_world(directory)
	_check(reopened.homestead_gardens.lifecycle("burrowes").beds.bed_0.state == "seed_sorted"
		and reopened.homestead_gardens.lifecycle("burrowes").beds.bed_0.crop_id == "carrot"
		and reopened.world_history_ledger.records.size() == 1
		and reopened.terrain.state_tiles.get_cell_source_id(seed_cell) == 1,
		"save/reopen restores the crop choice, Journal fact, and visible seed tray")
	reopened.free()
	await _cleanup(directory)

func _check_action_validation() -> void:
	var directory := _directory("resident-seed-sort-validation")
	var world := _open_world(directory)
	var himp: GladeResident = world._conversation_resident("marigold")
	_place_at_garden(himp)
	world.minute = 12 * 60
	himp.hunger = 50.0
	_check(not _resident_context(world, "marigold").get("offered_actions", []).has("sort_seeds"),
		"seed sorting is withheld when Marigold is too hungry")
	himp.hunger = 20.0
	_check(not world._can_do(world._conversation_resident("pip"), "sort_seeds"),
		"another resident cannot sort Marigold's garden seeds")
	world.minute = 18 * 60
	_check(not _resident_context(world, "marigold").get("offered_actions", []).has("sort_seeds"),
		"seed sorting closes outside its daytime work window")
	world.minute = 12 * 60
	var stale_context := _resident_context(world, "marigold")
	_check(stale_context.get("offered_actions", []).has("sort_seeds"),
		"a valid request context is captured before testing stale movement")
	himp.spot = WORLD.LANDMARKS.brook
	himp.position = WORLD.LANDMARKS.brook
	himp.intent = "brook"
	var stale_events := world.events.duplicate(true)
	var stale_history := world.world_history_ledger.capture_state()
	world.apply_thoughts({"marigold": {"thought": "The brook is quiet.",
		"action": "sort_seeds"}}, {"marigold": stale_context.get("offered_actions", [])})
	_check(himp.intent == "brook" and world.homestead_gardens.lifecycle("burrowes").next_empty_bed() == 0
		and world.events == stale_events and world.world_history_ledger.records == stale_history,
		"revalidation rejects a stale garden suggestion after the resident leaves")
	world.inference_available = false
	himp.spot = WORLD.LANDMARKS.burrowes_garden
	himp.position = WORLD.LANDMARKS.burrowes_garden
	himp.intent = "garden"
	_check(himp.intent != "sort_seeds",
		"the offline routine never triggers seed sorting as a fallback")
	for bed_id: String in world.homestead_gardens.lifecycle("burrowes").bed_ids:
		_check(world.homestead_gardens.lifecycle("burrowes").sort_seeds(bed_id, "carrot"),
			"test fixture fills %s with a valid sorted seed state" % bed_id)
	var full_context := _resident_context(world, "marigold")
	_check(not full_context.get("offered_actions", []).has("sort_seeds")
		and not world._can_do(himp, "sort_seeds"),
		"a full set of sorted beds makes another action impossible")
	var beds_before: Dictionary = world.homestead_gardens.lifecycle("burrowes").beds.duplicate(true)
	var events_before: Array = world.events.duplicate(true)
	var history_before := world.world_history_ledger.capture_state()
	himp.intent = "sort_seeds"
	world._arrive(himp)
	_check(world.homestead_gardens.lifecycle("burrowes").beds == beds_before and world.events == events_before
		and world.world_history_ledger.records == history_before,
		"arrival-time revalidation prevents duplicate work and duplicate Journal evidence")
	world.free()
	await _cleanup(directory)

func _check_autumn_seed_context() -> void:
	var directory := _directory("resident-seed-sort-autumn")
	var world := _open_world(directory)
	world.minute = 56 * WORLD.DAY + 12 * 60
	var himp: GladeResident = world._conversation_resident("marigold")
	_place_at_garden(himp)
	himp.hunger = 20.0
	var context := _resident_context(world, "marigold")
	_check(context.get("garden_seed_sorting", {}).get("crop", "") == "turnip",
		"Autumn inference context grounds sorting in the available turnip seeds")
	world.apply_thoughts({"marigold": {"thought": "I'll sort the turnip seeds.",
		"action": "sort_seeds"}}, {"marigold": context.get("offered_actions", [])})
	_check(world.homestead_gardens.lifecycle("burrowes").beds.bed_0.crop_id == "turnip"
		and world.world_history_ledger.records.back().subject_id == "turnip",
		"the validated Autumn action and its factual Journal record agree")
	world.free()
	await _cleanup(directory)

func _check_catch_up_matches_normal_play() -> void:
	var normal_directory := _directory("resident-seed-sort-normal")
	var normal := _open_world(normal_directory)
	_queue_inference_sort(normal)
	for _tick in CATCH_UP_TICKS:
		normal.advance()
	var normal_history := _seed_sort_records(normal)
	var normal_event := _seed_sort_event(normal)
	_check(normal_history.size() == 1 and not normal_event.is_empty(),
		"ordinary simulation completes a pending inference-selected seed sort")
	normal.free()
	await process_frame

	var away_directory := _directory("resident-seed-sort-catchup")
	var before_leave := _open_world(away_directory)
	_queue_inference_sort(before_leave)
	_check(before_leave.persist(), "pending inference-selected work saves before the visit ends")
	var saved: Dictionary = before_leave.journal.read("world")
	saved["saved_at"] = Time.get_unix_time_from_system() - WORLD.STEP * CATCH_UP_TICKS - 0.1
	_check(before_leave.journal.write("world", saved),
		"test marks the pending action as elapsed time for bounded catch-up")
	before_leave.free()
	await process_frame
	var returned := _open_world(away_directory)
	_check(returned.homestead_gardens.lifecycle("burrowes").beds.bed_0.state == "seed_sorted"
		and _seed_sort_records(returned) == normal_history
		and _seed_sort_event(returned) == normal_event,
		"catch-up uses the same arrival validation, visible result, event, and factual record")
	_check(str(returned.events.front().get("text", ""))
		.contains("Seeds were sorted for a garden bed."),
		"the return recap reports seed sorting that completed while away")
	returned.free()
	await _cleanup(normal_directory)
	await _cleanup(away_directory)

func _queue_inference_sort(world: GladeWorld) -> void:
	world.minute = 12 * 60
	var himp: GladeResident = world._conversation_resident("marigold")
	himp.spot = WORLD.LANDMARKS.burrowes_garden + Vector2(-40, 0)
	himp.position = himp.spot
	himp.intent = "garden"
	himp.trail.clear()
	himp.hunger = 20.0
	var context := _resident_context(world, "marigold")
	_check(context.get("offered_actions", []).has("sort_seeds"),
		"the resident can propose seed sorting from within the garden work area")
	world.apply_thoughts({"marigold": {"thought": "I'll sort these seeds before tending.",
		"action": "sort_seeds"}}, {"marigold": context.get("offered_actions", [])})
	_check(himp.intent == "sort_seeds" and not himp.trail.is_empty()
		and world.homestead_gardens.lifecycle("burrowes").beds.bed_0.state == "empty",
		"an inference proposal routes to the garden without applying the result early")

func _seed_sort_records(world: GladeWorld) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for record: Dictionary in world.world_history_ledger.records:
		if str(record.get("kind", "")) == HISTORY_KIND:
			result.append(record)
	return result

func _seed_sort_event(world: GladeWorld) -> Dictionary:
	for entry: Dictionary in world.events:
		if str(entry.get("text", "")).begins_with("Marigold sorted "):
			return entry
	return {}

func _has_event(world: GladeWorld, text: String) -> bool:
	for entry: Dictionary in world.events:
		if str(entry.get("text", "")) == text:
			return true
	return false

func _place_at_garden(himp: GladeResident) -> void:
	himp.spot = WORLD.LANDMARKS.burrowes_garden
	himp.position = WORLD.LANDMARKS.burrowes_garden
	himp.trail.clear()

func _resident_context(world: GladeWorld, resident_id: String) -> Dictionary:
	for context: Dictionary in world.perception(false):
		if str(context.get("id", "")) == resident_id:
			return context
	return {}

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
	for file_name: String in DirAccess.get_files_at(absolute_directory):
		DirAccess.remove_absolute(absolute_directory.path_join(file_name))
	DirAccess.remove_absolute(absolute_directory)

func _check(condition: bool, label: String) -> void:
	checks += 1
	if condition:
		print("PASS ", label)
	else:
		failed += 1
		push_error("FAIL " + label)
