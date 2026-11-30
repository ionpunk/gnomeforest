extends SceneTree

const WORLD := preload("res://scripts/world.gd")
const TERRAIN := preload("res://scripts/glade_terrain.gd")
const BRAIN := preload("res://scripts/brain.gd")
const CATCH_UP_TICKS := 24

var checks := 0
var failed := 0

func _initialize() -> void:
	await process_frame
	await _check_mine_discovery_and_route()
	await _check_inference_work_and_inventory_coordination()
	await _check_downstream_use_shared_path()
	await _check_validation_and_offline_rule()
	await _check_catch_up_and_save_idempotency()
	print("Resident mine work smoke: %d passed, %d failed" % [checks - failed, failed])
	quit(1 if failed > 0 else 0)

func _check_mine_discovery_and_route() -> void:
	var directory := _directory("mine-discovery")
	var world := _open_world(directory)
	var terrain := world.terrain
	var trails := terrain.get_node("Trails") as TileMapLayer
	var brook := terrain.get_node("Brook") as TileMapLayer
	var floor_details := terrain.get_node("ForestFloor") as TileMapLayer
	var forest := terrain.get_node("Forest") as TileMapLayer
	var old_growth := terrain.get_node("OldGrowth") as TileMapLayer

	var route_clear: bool = TERRAIN.ROCKY_RIDGE_SPUR.has(TERRAIN.MINE_TRAIL.front())
	for index in range(1, TERRAIN.MINE_TRAIL.size()):
		var from: Vector2i = TERRAIN.MINE_TRAIL[index - 1]
		var to: Vector2i = TERRAIN.MINE_TRAIL[index]
		var delta := to - from
		var center := Vector2(to * TERRAIN.TILE_SIZE) + Vector2.ONE * 16.0
		route_clear = route_clear and absi(delta.x) + absi(delta.y) == 1
		route_clear = route_clear and trails.get_cell_source_id(to) == 0
		route_clear = route_clear and brook.get_cell_source_id(to) < 0
		route_clear = route_clear and floor_details.get_cell_source_id(to) < 0
		route_clear = route_clear and forest.get_cell_source_id(to) < 0
		route_clear = route_clear and old_growth.get_cell_source_id(to) < 0
		route_clear = route_clear and not world.map_grid.is_point_solid(world._cell(center))
	_check(route_clear and WORLD.LANDMARKS.mine == TERRAIN.MINE_LANDMARK
		and terrain.region_name_at(WORLD.LANDMARKS.mine) == "Rocky Ridge",
		"the connected Rocky Ridge mine spur is dry, clear, walkable, and geographically separate from the river and pond")
	_check((_has_unique_log(floor_details.get_parent(), TERRAIN.MINE_TIMBER_ORIGIN) or (floor_details.get_cell_source_id(TERRAIN.MINE_TIMBER_ORIGIN) == 0
		and floor_details.get_cell_atlas_coords(TERRAIN.MINE_TIMBER_ORIGIN) == Vector2i(10, 8)
		and floor_details.get_cell_atlas_coords(TERRAIN.MINE_TIMBER_ORIGIN + Vector2i.RIGHT) == Vector2i(11, 8)))
		and floor_details.get_cell_source_id(Vector2i(29, -10)) == 1
		and floor_details.get_cell_source_id(Vector2i(31, -9)) == 1,
		"the mine head uses existing timber and slate-stone atlas props at native scale")

	var home_path := world.map_grid.get_point_path(
		world._cell(WORLD.LANDMARKS.home), world._cell(WORLD.LANDMARKS.mine))
	_check(not home_path.is_empty() and home_path[home_path.size() - 1] == WORLD.LANDMARKS.mine,
		"a resident can reach the mine from the glade over dry trails")

	var himp: GladeResident = world._conversation_resident("grum")
	himp.spot = WORLD.LANDMARKS.mine + Vector2(0, 32)
	himp.position = himp.spot
	var near_context := _resident_context(world, "grum")
	var clues: Array = near_context.get("ground_clues", [])
	var mine_clues := clues.filter(func(clue: Dictionary) -> bool:
		return clue.get("id") == "rocky_ridge_mine" and clue.get("fact") == WORLD.MINE_FACT)
	_check(mine_clues.size() == 1
		and near_context.get("nearby", {}).get("places", []).has("Rocky Ridge mine"),
		"a resident near the mine discovers its grounded clue and landmark in inference context")
	world.free()
	await _cleanup(directory)

func _check_inference_work_and_inventory_coordination() -> void:
	var directory := _directory("mine-work-inventory")
	var world := _open_world(directory)
	var himp: GladeResident = world._conversation_resident("grum")
	var pip: GladeResident = world._conversation_resident("pebble")
	world.minute = 10 * 60
	himp.hunger = 20.0
	himp.spot = WORLD.LANDMARKS.mine + Vector2(0, 32)
	himp.position = himp.spot
	himp.intent = "brook"
	himp.trail.clear()

	# Grum starts bonded with his son; clear that to test the no-bond case.
	for peer: GladeResident in world.cast:
		himp.relationships.erase(peer.id)
		peer.relationships.erase(himp.id)
	_check(not _resident_context(world, "grum").get("offered_actions", []).has("mine_work"),
		"mine work is not offered before Grum has a familiar neighbor bond")

	himp.relationships[pip.id] = 1
	pip.relationships[himp.id] = 1
	var context := _resident_context(world, "grum")
	var offered: Array = context.get("offered_actions", [])
	_check(offered.has("mine_work")
		and context.get("offered_goals", []).has({"activity": "mine_work", "target": "mine"})
		and context.get("mine_work", {}).get("resource", "") == "ridge_stone"
		and context.get("mine_work", {}).get("companion", "") == pip.label,
		"grounded inference context offers mine_work when route, daytime schedule, bond, and inventory capacity support it")

	var brain: GladeBrain = BRAIN.new()
	var prompt: Array[Dictionary] = brain._prompt_context([context], 1)
	var prompt_world: Dictionary = prompt[0].get("world_context", {})
	brain.free()
	_check(prompt_world.get("mine_work", {}).get("resource", "") == "ridge_stone",
		"the inference prompt carries the validated mine work context")

	world.apply_thoughts({"grum": {
		"thought": "I can quarry a ridge stone for our forest path.",
		"goal": {"activity": "mine_work", "target": "mine"}
	}}, {"grum": offered}, {"grum": context})
	_check(himp.intent == "mine_work" and himp.goal_target == "mine"
		and not himp.trail.is_empty()
		and world.inventory_count("grum", "ridge_stone") == 0,
		"an inference-proposed mine_work goal routes Grum to the mine without awarding the stone early")

	world.set_inference_available(false)
	var steps := 0
	while not himp.trail.is_empty() and steps < 32:
		world.advance()
		steps += 1
	world.set_inference_available(true)
	_check(himp.spot == WORLD.LANDMARKS.mine
		and world.inventory_count("grum", "ridge_stone") == 1
		and world.inventory_slot_count("grum") == 1
		and world.last_mine_work_day == 0
		and _has_event(world, "Grum quarried a ridge stone at the Rocky Ridge mine."),
		"arrival at the mine validates work and awards one ridge stone in the inventory")

	_check(not _resident_context(world, "grum").get("offered_actions", []).has("mine_work"),
		"occasional mine work is offered at most once per day")

	world.minute = WORLD.DAY + 10 * 60
	himp.hunger = 20.0
	world.try_remove_inventory_item("grum", "ridge_stone")
	world.try_add_inventory_item("grum", "ridge_stone", 2)
	_check(world.inventory_count("grum", "ridge_stone") == 2
		and not world.can_add_inventory_item("grum", "ridge_stone")
		and not _resident_context(world, "grum").get("offered_actions", []).has("mine_work"),
		"a full ridge-stone stack prevents offering or awarding another stone")

	world.try_remove_inventory_item("grum", "clover_sprig")
	world.try_add_inventory_item("grum", "ridge_stone", 2)
	_check(world.inventory_count("grum", "ridge_stone") == 2
		and not world.can_add_inventory_item("grum", "ridge_stone")
		and not _resident_context(world, "grum").get("offered_actions", []).has("mine_work"),
		"reaching the ridge stone stack limit of 2 prevents offering additional mine work")
	world.free()
	await _cleanup(directory)

func _check_downstream_use_shared_path() -> void:
	var directory := _directory("mine-downstream-use")
	var world := _open_world(directory)
	var himp: GladeResident = world._conversation_resident("grum")
	var pip: GladeResident = world._conversation_resident("pebble")
	world.minute = WORLD.DAY + 11 * 60
	himp.hunger = 20.0
	himp.relationships[pip.id] = 1
	pip.relationships[himp.id] = 1
	himp.spot = WORLD.LANDMARKS.stump + Vector2(-32, 0)
	himp.position = himp.spot
	himp.intent = "brook"
	himp.trail.clear()
	world.try_add_inventory_item("grum", "ridge_stone", 1)

	var context := _resident_context(world, "grum")
	var offered: Array = context.get("offered_actions", [])
	var inv_items: Array = context.get("inventory", {}).get("items", [])
	_check(offered.has("lay_ridge_stone")
		and context.get("offered_goals", []).has({"activity": "lay_ridge_stone", "target": "stump"})
		and not inv_items.is_empty() and inv_items[0].get("id") == "ridge_stone"
		and inv_items[0].get("use_action") == "lay_ridge_stone"
		and world.inventory_display("grum").contains("Ridge stone   ×1 / 2"),
		"carrying a ridge stone with an eligible partner offers lay_ridge_stone and shows it in inventory details")

	world.apply_thoughts({"grum": {
		"thought": "I will lay this ridge stone along the forest path.",
		"action": "lay_ridge_stone"
	}}, {"grum": offered}, {"grum": context})
	_check(himp.intent == "lay_ridge_stone" and not himp.trail.is_empty(),
		"an inference-selected lay_ridge_stone proposal routes Grum to the forest path meeting stump")

	while not himp.trail.is_empty():
		world.advance()
	_check(world.inventory_count("grum", "ridge_stone") == 0
		and world.shared_path_project.get("stage", 0) == 1
		and world.shared_path_project.get("pair", []) == ["grum", "pebble"]
		and world.terrain.shared_path_project_stage == 1
		and world._bond_score(himp, pip) == 2
		and _has_event(world, "Grum laid a ridge stone along the forest path (stage 1)."),
		"arrival consumes one ridge stone, advances the Shared Path Project stage and visuals, and strengthens the partner bond")

	world.try_add_inventory_item("grum", "ridge_stone", 1)
	_check(not world._can_do(himp, "lay_ridge_stone"),
		"the Shared Path Project cannot advance twice on the same glade day")
	world.free()
	await _cleanup(directory)

func _check_validation_and_offline_rule() -> void:
	var directory := _directory("mine-validation-offline")
	var world := _open_world(directory)
	var himp: GladeResident = world._conversation_resident("grum")
	var pip: GladeResident = world._conversation_resident("pebble")
	himp.relationships[pip.id] = 1
	pip.relationships[himp.id] = 1
	world.minute = 11 * 60
	himp.hunger = 55.0
	_check(not world._can_do(himp, "mine_work"),
		"mine work is withheld when Grum is hungry")
	himp.hunger = 20.0
	_check(not world._can_do(pip, "mine_work") and not world._can_do(pip, "lay_ridge_stone"),
		"only Grum can perform gnome mine work or lay ridge stone")
	world.minute = 20 * 60
	_check(not world._can_do(himp, "mine_work"),
		"mine work closes outside the daytime work window")

	world.minute = 10 * 60
	world.set_inference_available(false)
	for tick in 300:
		world.advance()
		if himp.intent in ["mine_work", "lay_ridge_stone"]:
			break
	_check(himp.intent not in ["mine_work", "lay_ridge_stone"]
				and world.inventory_count("grum", "ridge_stone") == 0,
		"unavailable inference never invents offline mine work or stone laying")
	world.free()
	await _cleanup(directory)

func _check_catch_up_and_save_idempotency() -> void:
	var directory := _directory("mine-catchup-save")
	var world := _open_world(directory)
	var himp: GladeResident = world._conversation_resident("grum")
	var pip: GladeResident = world._conversation_resident("pebble")
	world.minute = 11 * 60
	himp.hunger = 15.0
	himp.relationships[pip.id] = 1
	pip.relationships[himp.id] = 1
	himp.spot = WORLD.LANDMARKS.mine + Vector2(0, 32)
	himp.position = himp.spot
	himp.intent = "brook"
	himp.trail.clear()
	for actor: GladeResident in world.cast:
		if actor != himp:
			actor.until = world.minute + 10000

	var context := _resident_context(world, "grum")
	var offered: Array = context.get("offered_actions", [])
	world.apply_thoughts({"grum": {
		"thought": "I will quarry one stone before heading back.",
		"action": "mine_work"
	}}, {"grum": offered}, {"grum": context})
	_check(himp.intent == "mine_work" and not himp.trail.is_empty()
		and world.inventory_count("grum", "ridge_stone") == 0,
		"pending mine work route is active before saving for catch-up")
	_check(world.persist(), "save pending mine work before absence")
	var saved: Dictionary = world.journal.read("world")
	saved["saved_at"] = Time.get_unix_time_from_system() - WORLD.STEP * CATCH_UP_TICKS - 0.1
	_check(world.journal.write("world", saved), "age the save for bounded catch-up")
	world.free()
	await process_frame

	var returned := _open_world(directory)
	var returned_himp: GladeResident = returned._conversation_resident("grum")
	var mine_records := _mine_records(returned)
	_check(returned.inventory_count("grum", "ridge_stone") == 1
		and returned.last_mine_work_day == 0
		and mine_records.size() == 1
		and str(returned.events.front().get("text", "")).contains("Grum quarried a ridge stone at the mine."),
		"catch-up completes pending mine work and awards the ridge stone and history record exactly once")

	returned_himp.spot = WORLD.LANDMARKS.mine
	returned_himp.position = returned_himp.spot
	returned_himp.intent = "mine_work"
	returned._arrive(returned_himp)
	_check(returned.inventory_count("grum", "ridge_stone") == 1
		and _mine_records(returned).size() == 1,
		"arrival revalidation prevents duplicate resource awards on the same day")

	_check(returned.persist(), "save after catch-up mine work completion")
	var saved_after: Dictionary = returned.journal.read("world")
	saved_after["saved_at"] = Time.get_unix_time_from_system() - WORLD.STEP * CATCH_UP_TICKS - 0.1
	_check(returned.journal.write("world", saved_after), "age the post-award save for a second reopen")
	returned.free()
	await process_frame

	var reopened := _open_world(directory)
	_check(reopened.inventory_count("grum", "ridge_stone") == 1
		and reopened.last_mine_work_day == 0
		and _mine_records(reopened).size() == 1,
		"reopening and catching up again preserves the single ridge stone award without duplication")
	reopened.free()
	await _cleanup(directory)

func _open_world(directory: String) -> GladeWorld:
	var world: GladeWorld = WORLD.new()
	root.add_child(world)
	world.open_world(directory, false)
	world.set_process(false)
	return world

func _resident_context(world: GladeWorld, resident_id: String) -> Dictionary:
	for entry: Dictionary in world.perception(false):
		if entry.get("id", "") == resident_id:
			return entry
	return {}

func _mine_records(world: GladeWorld) -> Array[Dictionary]:
	var records: Array[Dictionary] = []
	for record: Dictionary in world.world_history_ledger.records:
		if record.get("kind", "") == "mine_work":
			records.append(record)
	return records

func _has_event(world: GladeWorld, text: String) -> bool:
	for entry: Dictionary in world.events:
		if str(entry.get("text", "")) == text:
			return true
	return false

func _directory(prefix: String) -> String:
	var path := "user://%s-%d" % [prefix, Time.get_ticks_usec()]
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path))
	return path

func _cleanup(directory: String) -> void:
	await process_frame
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

func _has_unique_log(terrain_node: Node, cell: Vector2i) -> bool:
	for log_prop: Dictionary in terrain_node.log_props:
		if log_prop.cell == cell:
			return true
	return false
