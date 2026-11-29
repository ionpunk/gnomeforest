extends SceneTree

const WORLD := preload("res://scripts/world.gd")

var failed := 0

func _initialize() -> void:
	await process_frame
	var directory := "user://homestead-gardens-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var world: GladeWorld = WORLD.new()
	root.add_child(world)
	world.open_world(directory, false)
	var gardens = world.homestead_gardens
	var expected_beds := {"ashbark": 2, "quill": 2, "mossback": 1, "cobblestitch": 2, "underhill": 1, "burrowes": 3}
	var sizes_ok := gardens.keys().size() == expected_beds.size()
	for key: String in expected_beds:
		sizes_ok = sizes_ok and gardens.has(key) and gardens.bed_cells(key).size() == expected_beds[key]
	check(sizes_ok, "each homestead has a garden sized to its household")
	var grum: GladeResident = world._conversation_resident("grum")
	var hazel: GladeResident = world._conversation_resident("hazel")
	var himp: GladeResident = world._conversation_resident("himp")
	check(world._garden_key(grum) == "ashbark" and world._garden_key(hazel) == "underhill"
		and world._garden_key(himp) == "", "villagers map to their household's garden; Himp keeps his own")
	check(not world._route_for_action(grum, "garden").is_empty() and not world._route_for_action(hazel, "garden").is_empty(),
		"villagers can walk to their garden")
	var himp_garden_before: int = world.garden
	grum.hunger = 10.0
	check(world._can_do(grum, "garden") and not world._can_do(grum, "harvest"),
		"a villager may tend an empty garden but has nothing to harvest")
	var context: Dictionary = {}
	for entry: Dictionary in world.perception(false):
		if entry.id == "grum":
			context = entry
	check((context.offered_actions as Array).has("garden") and not (context.offered_actions as Array).has("harvest"),
		"the tend action is offered to the villager, harvest is not yet")
	var goal_for_garden: Dictionary = {}
	for goal: Dictionary in context.offered_goals:
		if goal.activity == "garden":
			goal_for_garden = goal
	check(goal_for_garden.get("target", "") == "ashbark_garden", "the offered goal names the villager's own garden")
	# Three visits ripen one bed of a two-bed garden.
	grum.spot = gardens.tend_spot("ashbark")
	for visit in 3:
		grum.intent = "garden"
		world._arrive(grum)
	var stages: Array[int] = gardens.lifecycle("ashbark").growth_stages()
	check(stages.has(3) or (stages[0] + stages[1]) == 3, "tending raises the garden's crops (%s)" % str(stages))
	check(world.garden == himp_garden_before, "tending a homestead garden does not touch Himp's garden")
	# Make a bed ripe and harvest it.
	gardens.lifecycle("underhill").beds["bed_0"] = {"state": "ripe", "growth_stage": 3, "crop_id": "carrot"}
	hazel.hunger = 70.0
	check(gardens.ready_count("underhill") == 1 and world._can_do(hazel, "harvest"),
		"a hungry villager may harvest a ripe crop")
	check(world._goal_context(hazel).facts["garden.ready_count"] == 1,
		"the goal ledger reads the villager's own garden")
	hazel.spot = gardens.tend_spot("underhill")
	hazel.intent = "harvest"
	world._arrive(hazel)
	check(gardens.ready_count("underhill") == 0 and hazel.hunger < 70.0,
		"harvesting empties the bed and eases hunger")
	# The crop shows on the terrain.
	gardens.lifecycle("ashbark").beds["bed_0"] = {"state": "growing", "growth_stage": 2, "crop_id": "carrot"}
	world._refresh_decor()
	var cell: Vector2i = gardens.bed_cells("ashbark")[0]
	check(world.terrain.state_tiles.get_cell_source_id(cell) != -1, "a growing crop is drawn in its bed")
	check(world.terrain.homestead_soil != null and world.terrain.homestead_soil.get_child_count() == 11,
		"placeholder soil is drawn under every bed (eleven beds)")
	# Saves keep the gardens, and an older save without them loads empty.
	gardens.lifecycle("burrowes").beds["bed_1"] = {"state": "growing", "growth_stage": 1, "crop_id": "turnip"}
	check(world.persist(), "the world saves with homestead gardens")
	world.free()
	await process_frame
	var reopened: GladeWorld = WORLD.new()
	root.add_child(reopened)
	reopened.open_world(directory, false)
	var saved_bed: Dictionary = reopened.homestead_gardens.lifecycle("burrowes").beds["bed_1"]
	check(int(saved_bed.growth_stage) == 1 and saved_bed.crop_id == "turnip", "garden state survives reopening")
	var data: Dictionary = reopened.journal.read("world")
	data.erase("homestead_gardens")
	data["saved_at"] = Time.get_unix_time_from_system() + 3600.0
	check(reopened.journal.write("world", data), "prepare an older save without homestead gardens")
	reopened.free()
	await process_frame
	var legacy: GladeWorld = WORLD.new()
	root.add_child(legacy)
	legacy.open_world(directory, false)
	check(legacy.homestead_gardens.ready_count("ashbark") == 0
		and legacy.homestead_gardens.lifecycle("burrowes").growth_stages() == [0, 0, 0],
		"an older save loads with empty homestead gardens")
	legacy.free()
	await process_frame
	for path: String in DirAccess.get_files_at(directory):
		DirAccess.remove_absolute(directory.path_join(path))
	DirAccess.remove_absolute(directory)
	print("Homestead garden checks: %d failed" % failed)
	quit(1 if failed > 0 else 0)

func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failed += 1
		push_error("FAIL " + label)
