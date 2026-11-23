extends SceneTree

const WORLD := preload("res://scripts/world.gd")
const LIFECYCLE := preload("res://scripts/garden_lifecycle.gd")

var checks := 0
var failed := 0

func _initialize() -> void:
	await process_frame
	_check_lifecycle_identity_and_migration()
	await _check_world_roundtrip_and_carrot_behavior()
	print("Garden variety smoke: %d passed, %d failed" % [checks - failed, failed])
	quit(1 if failed > 0 else 0)

func _check_lifecycle_identity_and_migration() -> void:
	var lifecycle: GardenLifecycle = LIFECYCLE.new()
	var mixed := {"version": 1, "beds": {
		"bed_0": {"state": "growing", "growth_stage": 2, "crop_id": "turnip"},
		"bed_1": {"state": "ripe", "growth_stage": 3, "crop_id": "carrot"},
		"bed_2": {"state": "empty", "growth_stage": 0, "crop_id": "turnip"}}}
	check(lifecycle.restore_state(mixed) == [2, 3, 0],
		"crop identities restore without changing per-bed growth stages")
	check(lifecycle.beds.bed_0.crop_id == "turnip"
		and lifecycle.beds.bed_1.crop_id == "carrot"
		and lifecycle.beds.bed_2.crop_id.is_empty(),
		"mixed identities round-trip and empty beds remain crop-free")
	var roundtrip := LIFECYCLE.new()
	roundtrip.restore_state(lifecycle.capture_state())
	check(roundtrip.beds.bed_0.crop_id == "turnip"
		and roundtrip.beds.bed_1.crop_id == "carrot"
		and roundtrip.beds.bed_2.crop_id.is_empty(),
		"lifecycle capture and restore preserve mixed crop identities")
	var malformed := {"beds": {
		"bed_0": {"state": "growing", "growth_stage": 1, "crop_id": "potato"},
		"bed_1": {"state": "ripe", "growth_stage": 3, "crop_id": 17},
		"bed_2": {"state": "empty", "growth_stage": 0, "crop_id": "turnip"}}}
	lifecycle.restore_state(malformed)
	check(lifecycle.beds.bed_0.crop_id == "carrot"
		and lifecycle.beds.bed_1.crop_id == "carrot"
		and lifecycle.beds.bed_2.crop_id.is_empty(),
		"unknown or malformed identity defaults to carrot only for nonempty beds")
	lifecycle.restore_state({"beds": {
		"bed_0": {"state": "planted", "growth_stage": 0}}})
	check(lifecycle.beds.bed_0.crop_id == "carrot",
		"a nonempty pre-identity lifecycle bed defaults to carrot")
	check(lifecycle.restore_state(null, [2, 0, 3]) == [2, 0, 3]
		and lifecycle.beds.bed_0.crop_id == "carrot"
		and lifecycle.beds.bed_1.crop_id.is_empty()
		and lifecycle.beds.bed_2.crop_id == "carrot",
		"legacy per-bed growth maps each nonempty plot to carrot")
	check(lifecycle.restore_state(null, null, 2) == [2, 0, 0]
		and lifecycle.beds.bed_0.crop_id == "carrot"
		and lifecycle.beds.bed_1.crop_id.is_empty(),
		"legacy shared carrot growth migrates to carrot in bed zero only")
	lifecycle.restore_state({"beds": {
		"bed_0": {"state": "growing", "growth_stage": 1, "crop_id": "turnip"}}})
	var stages: Array[int] = lifecycle.growth_stages()
	lifecycle.sync_growth_stages(stages)
	check(lifecycle.beds.bed_0.crop_id == "turnip"
		and lifecycle.beds.bed_1.crop_id.is_empty(),
		"syncing the compatibility growth array preserves existing identities")
	lifecycle.sync_growth_stages([0, 1, 0])
	check(lifecycle.beds.bed_0.crop_id.is_empty()
		and lifecycle.beds.bed_1.crop_id == "carrot",
		"a newly nonempty compatibility bed defaults to carrot")

func _check_world_roundtrip_and_carrot_behavior() -> void:
	var directory := "user://garden-variety-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var world: GladeWorld = WORLD.new()
	root.add_child(world)
	world.open_world(directory, false)
	world.garden_plot_growth = [2, 3, 0]
	world.garden_lifecycle.restore_state({"beds": {
		"bed_0": {"state": "growing", "growth_stage": 2, "crop_id": "turnip"},
		"bed_1": {"state": "ripe", "growth_stage": 3, "crop_id": "carrot"},
		"bed_2": {"state": "empty", "growth_stage": 0, "crop_id": ""}}})
	world.garden_plot_growth = world.garden_lifecycle.growth_stages()
	check(world.persist(), "world saves crop identities beside compatibility growth stages")
	world.free()
	var reopened: GladeWorld = WORLD.new()
	root.add_child(reopened)
	reopened.open_world(directory, false)
	check(reopened.garden_plot_growth == [2, 3, 0]
		and reopened.garden_lifecycle.beds.bed_0.crop_id == "turnip"
		and reopened.garden_lifecycle.beds.bed_1.crop_id == "carrot"
		and reopened.garden_lifecycle.beds.bed_2.crop_id.is_empty(),
		"world save/reopen keeps mixed identities consistent with garden_plot_growth")
	var saved: Dictionary = reopened.journal.read("world")
	saved.erase("garden_lifecycle")
	saved["garden_plots"] = [2, 0, 3]
	check(reopened.journal.write("world", saved), "test writes a legacy garden_plots save")
	reopened.free()
	var legacy_plots: GladeWorld = WORLD.new()
	root.add_child(legacy_plots)
	legacy_plots.open_world(directory, false)
	check(legacy_plots.garden_plot_growth == [2, 0, 3]
		and legacy_plots.garden_lifecycle.beds.bed_0.crop_id == "carrot"
		and legacy_plots.garden_lifecycle.beds.bed_2.crop_id == "carrot",
		"world restores legacy per-bed growth as carrot identities")
	var legacy_shared: Dictionary = legacy_plots.journal.read("world")
	legacy_shared.erase("garden_lifecycle")
	legacy_shared.erase("garden_plots")
	legacy_shared["carrot_growth"] = 2
	check(legacy_plots.journal.write("world", legacy_shared), "test writes a shared carrot_growth save")
	legacy_plots.free()
	var shared: GladeWorld = WORLD.new()
	root.add_child(shared)
	shared.open_world(directory, false)
	check(shared.garden_plot_growth == [2, 0, 0]
		and shared.garden_lifecycle.beds.bed_0.crop_id == "carrot"
		and shared.garden_lifecycle.beds.bed_1.crop_id.is_empty(),
		"world migrates legacy shared carrot growth to bed zero as carrot")
	shared.garden_plot_growth = [0, 0, 0]
	shared.garden_lifecycle.sync_growth_stages(shared.garden_plot_growth)
	var himp: GladeResident = shared.cast[0]
	himp.intent = "garden"
	himp.spot = WORLD.LANDMARKS.garden
	shared._arrive(himp)
	check(shared.garden_plot_growth == [0, 1, 0]
		and shared.garden_lifecycle.beds.bed_1.crop_id == "carrot",
		"existing carrot tending still advances its selected bed by one stage")
	shared.garden_plot_growth = [3, 0, 0]
	shared.garden_lifecycle.sync_growth_stages(shared.garden_plot_growth)
	himp.intent = "harvest"
	himp.spot = WORLD.LANDMARKS.garden
	himp.hunger = 60.0
	shared._arrive(himp)
	check(shared.garden_plot_growth == [0, 0, 0]
		and shared.meals_eaten.carrot == 1
		and shared.garden_lifecycle.beds.bed_0.crop_id.is_empty(),
		"existing carrot harvest and meal behavior is unchanged and clears crop identity")
	var season_boundaries := {
		0: "Spring", 28 * WORLD.DAY - 1: "Spring", 28 * WORLD.DAY: "Summer",
		56 * WORLD.DAY - 1: "Summer", 56 * WORLD.DAY: "Autumn",
		84 * WORLD.DAY - 1: "Autumn", 84 * WORLD.DAY: "Winter"}
	for boundary_minute: int in season_boundaries:
		shared.minute = boundary_minute
		var season: String = season_boundaries[boundary_minute]
		check(shared.current_season() == season
			and GardenLifecycle.crop_for_season(season) == ("turnip" if season == "Autumn" else "carrot"),
			"crop choice is deterministic at %s boundary minute %d" % [season, boundary_minute])
	shared.minute = 56 * WORLD.DAY - 1
	shared.garden_plot_growth = [0, 0, 0]
	shared.garden_lifecycle.sync_growth_stages(shared.garden_plot_growth)
	shared.garden = 2
	himp.intent = "garden"
	shared._arrive(himp)
	check(shared.garden_lifecycle.beds.bed_0.crop_id == "carrot",
		"an empty bed started outside Autumn uses the existing carrot")
	shared.garden_plot_growth = [0, 0, 0]
	shared.garden_lifecycle.sync_growth_stages(shared.garden_plot_growth)
	shared.garden = 2
	shared.minute = 84 * WORLD.DAY - 1
	himp.intent = "garden"
	shared._arrive(himp)
	check(shared.current_season() == "Autumn"
		and shared.garden_plot_growth == [1, 0, 0]
		and shared.garden_lifecycle.beds.bed_0.crop_id == "turnip",
		"a new empty Autumn bed starts as a turnip on its first tending")
	var before_catchup := shared.minute
	himp.hunger = 0.0
	himp.until = before_catchup + 2 * WORLD.DAY
	shared._catch_up(Time.get_unix_time_from_system() - WORLD.STEP * (WORLD.DAY + 50))
	check(shared.minute - before_catchup == WORLD.DAY and shared.current_season() == "Winter"
		and shared.garden_lifecycle.beds.bed_0.crop_id == "turnip",
		"bounded catch-up crosses the Autumn rollover without changing the growing crop")
	check(shared.persist(), "the growing turnip saves after the season rollover")
	shared.free()
	var turnip_world: GladeWorld = WORLD.new()
	root.add_child(turnip_world)
	turnip_world.open_world(directory, false)
	check(turnip_world.garden_lifecycle.beds.bed_0.crop_id == "turnip"
		and turnip_world.garden_plot_growth == [1, 0, 0],
		"turnip identity and growth survive world save and reopen")
	var turnip_himp: GladeResident = turnip_world.cast[0]
	turnip_world.minute = 84 * WORLD.DAY + 7 * 60
	turnip_world.garden = 2
	turnip_world.garden_plot_growth = [1, 0, 0]
	turnip_world.garden_lifecycle.sync_growth_stages(turnip_world.garden_plot_growth)
	for tending in 7:
		turnip_himp.intent = "garden"
		turnip_himp.spot = WORLD.LANDMARKS.garden
		turnip_world._arrive(turnip_himp)
	check(turnip_world.garden_plot_growth[0] == 3
		and turnip_world.garden_lifecycle.beds.bed_0.crop_id == "turnip"
		and turnip_world._first_ripe_garden_plot() == 0,
		"round-robin growth keeps a turnip identity and selects its ripe bed")
	turnip_world.garden_plot_growth = [3, 0, 0]
	turnip_world.garden_lifecycle.sync_growth_stages(turnip_world.garden_plot_growth)
	turnip_himp.hunger = 60.0
	check(turnip_world._routine(turnip_himp) == "harvest",
		"hunger priority still selects a ripe turnip meal")
	var turnip_events_before := _event_count(turnip_world, "Himp harvested and ate a turnip.")
	turnip_himp.intent = "harvest"
	turnip_himp.spot = WORLD.LANDMARKS.garden
	turnip_world._arrive(turnip_himp)
	check(turnip_world.meals_eaten.turnip == 1 and turnip_world.meals_eaten.carrot == 0
		and turnip_himp.hunger == 2.0
		and turnip_himp.last_item_action == "turnip_harvest"
		and turnip_himp.thought == "That turnip was sweet and just right."
		and _event_count(turnip_world, "Himp harvested and ate a turnip.") == turnip_events_before + 1,
		"turnip harvest records one crop-specific event, memory key, count, and meal")
	check(turnip_world._remember_item(turnip_himp, "turnip_harvest")
		== "I remember the tender turnip I grew in the autumn garden."
		and turnip_world.meals_eaten.turnip == 1,
		"a later recollection names the turnip without incrementing its meal count")
	var turnip_events_after := _event_count(turnip_world, "Himp harvested and ate a turnip.")
	turnip_himp.intent = "harvest"
	turnip_world._arrive(turnip_himp)
	check(turnip_world.meals_eaten.turnip == 1
		and _event_count(turnip_world, "Himp harvested and ate a turnip.") == turnip_events_after,
		"a repeat arrival cannot count or report the same harvested turnip twice")
	turnip_himp.hunger = 60.0
	turnip_world.foods.berries = 4
	check(turnip_world._routine(turnip_himp) == "forage",
		"without a ripe crop the existing hungry-gnome forage fallback remains available")
	turnip_world.free()
	await process_frame
	var absolute_directory := ProjectSettings.globalize_path(directory)
	for file: String in DirAccess.get_files_at(directory):
		DirAccess.remove_absolute(absolute_directory.path_join(file))
	DirAccess.remove_absolute(absolute_directory)

func _event_count(world: GladeWorld, event_text: String) -> int:
	var count := 0
	for event: Dictionary in world.events:
		if event.get("text") == event_text:
			count += 1
	return count

func check(condition: bool, label: String) -> void:
	checks += 1
	if condition:
		print("PASS ", label)
	else:
		failed += 1
		push_error("FAIL " + label)
