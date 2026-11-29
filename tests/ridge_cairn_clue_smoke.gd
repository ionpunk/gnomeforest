extends SceneTree

const WORLD := preload("res://scripts/world.gd")
const TERRAIN := preload("res://scripts/glade_terrain.gd")
const BRAIN := preload("res://scripts/brain.gd")

var checks := 0
var failed := 0

func _initialize() -> void:
	await process_frame
	await _run_clue_checks()
	print("Ridge cairn clue smoke: %d passed, %d failed" % [checks - failed, failed])
	quit(1 if failed > 0 else 0)

func _run_clue_checks() -> void:
	var directory := "user://ridge-cairn-clue-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var world: GladeWorld = WORLD.new()
	root.add_child(world)
	world.open_world(directory, false)
	world.set_process(false)

	var cairn_position: Vector2 = WORLD.LANDMARKS.ridge_cairn
	var cairn_cell := Vector2i(33, -8)
	var floor_details := world.terrain.get_node("ForestFloor") as TileMapLayer
	var trails := world.terrain.get_node("Trails") as TileMapLayer
	var expected_stones := {
		Vector2i(32, -8): Vector2i(12, 6),
		Vector2i(33, -9): Vector2i(14, 6),
		Vector2i(34, -8): Vector2i(13, 6),
	}
	var visible_cairn := cairn_position == TERRAIN.ROCKY_RIDGE_LANDMARK \
		and world.terrain.region_name_at(cairn_position) == "Rocky Ridge" \
		and not world.map_grid.is_point_solid(world._cell(cairn_position)) \
		and trails.get_cell_source_id(cairn_cell) == 0
	for cell: Vector2i in expected_stones:
		visible_cairn = visible_cairn and floor_details.get_cell_source_id(cell) == 1 \
			and floor_details.get_cell_atlas_coords(cell) == expected_stones[cell]
	_check(visible_cairn and TERRAIN.TILE_SIZE == 32
		and world.terrain.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST,
		"the native-scale existing stone cairn visibly frames a walkable Rocky Ridge trail stand")

	var pip: GladeResident = world._conversation_resident("pip")
	for actor: GladeResident in world.cast:
		actor.intent = "brook"
		actor.trail.clear()
		actor.until = world.minute
	world.set_inference_available(false)
	world.advance()
	_check(pip.intent != "inspect_cairn",
		"offline simulation does not add an authored cairn-inspection routine")
	world.set_inference_available(true)

	var far_position := Vector2(30 * TERRAIN.TILE_SIZE + 16, -11 * TERRAIN.TILE_SIZE + 16)
	pip.spot = far_position
	pip.position = far_position
	var far_context := _context_for(world, "pip")
	_check(far_context.get("region") == "Rocky Ridge"
		and far_context.get("ground_clues", []).is_empty()
		and not far_context.get("offered_actions", []).has("inspect_cairn"),
		"the cairn fact and inspection action are withheld outside their discovery range")

	var near_position := Vector2(33 * TERRAIN.TILE_SIZE + 16, -7 * TERRAIN.TILE_SIZE + 16)
	pip.spot = near_position
	pip.position = near_position
	var near_context := _context_for(world, "pip")
	var clues: Array = near_context.get("ground_clues", [])
	var offered: Array = near_context.get("offered_actions", [])
	_check(clues.size() == 1 and clues[0].get("id") == "ridge_cairn"
		and clues[0].get("type") == "stone cairn"
		and clues[0].get("region") == "Rocky Ridge"
		and clues[0].get("fact") == WORLD.RIDGE_CAIRN_FACT
		and near_context.get("nearby", {}).get("places", []).has("Rocky Ridge cairn"),
		"nearby inference context identifies only the factual Rocky Ridge cairn clue")
	var brain: GladeBrain = BRAIN.new()
	var prompt_batch: Array[Dictionary] = brain._prompt_context([near_context], 0)
	var prompt_context: Dictionary = prompt_batch[0].get("world_context", {})
	var prompt_clues: Array = prompt_context.get("ground_clues", [])
	_check(offered.has("inspect_cairn")
		and near_context.get("offered_goals", []).has(
			{"activity": "inspect_cairn", "target": "ridge_cairn"})
		and prompt_clues.size() == 1 and prompt_clues[0].get("fact") == WORLD.RIDGE_CAIRN_FACT
		and BRAIN.SYSTEM.contains("world_context.ground_clues"),
		"configured inference receives the visible clue and its matching offered goal")
	brain.free()

	var stale_offered: Array = offered.duplicate()
	var stale_request := near_context.duplicate(true)
	pip.spot = far_position
	pip.position = far_position
	pip.intent = "brook"
	pip.trail.clear()
	world.apply_thoughts({"pip": {"thought": "I will inspect the trail stones.",
		"action": "inspect_cairn"}}, {"pip": stale_offered}, {"pip": stale_request})
	_check(pip.intent == "brook" and pip.trail.is_empty(),
		"a previously offered inspection is rejected after the resident leaves the clue's range")
	var current_far_context := _context_for(world, "pip")
	world.apply_thoughts({"pip": {"thought": "I will inspect the trail stones.",
		"action": "inspect_cairn"}}, {"pip": ["inspect_cairn"]},
		{"pip": current_far_context})
	_check(pip.intent == "brook" and pip.trail.is_empty(),
		"a forged current offer cannot make an out-of-range inspection valid")

	pip.spot = near_position
	pip.position = near_position
	pip.intent = "brook"
	pip.trail.clear()
	for actor: GladeResident in world.cast:
		actor.until = world.minute + 10000
	# Decision ticks only apply a proposal to a resident who is ready to decide.
	pip.until = world.minute
	near_context = _context_for(world, "pip")
	offered = near_context.get("offered_actions", [])
	var proposed_thought := "Those stones mark the ridge trail."
	world.apply_thoughts({"pip": {"thought": proposed_thought,
		"action": "inspect_cairn"}}, {"pip": offered}, {"pip": near_context})
	_check(pip.intent == "inspect_cairn" and pip.goal_target == "ridge_cairn"
		and not pip.trail.is_empty(),
		"a current model proposal routes the resident to inspect the cairn")

	world.set_inference_available(false)
	var steps := 0
	while not pip.trail.is_empty() and steps < 100:
		world.advance()
		steps += 1
	_check(pip.spot == cairn_position and pip.thought == proposed_thought
		and not world.events.is_empty()
		and world.events[0].text.contains("inspected the Rocky Ridge trail cairn"),
		"the inspection completes at the cairn, records its visit, and preserves the model's thought")
	_check(world.persist(), "save the resident's grounded trail-clue action")
	world.free()

	var reopened: GladeWorld = WORLD.new()
	root.add_child(reopened)
	reopened.open_world(directory, false)
	var restored_pip: GladeResident = reopened._conversation_resident("pip")
	_check(restored_pip.spot == cairn_position and restored_pip.intent == "inspect_cairn"
		and restored_pip.goal_target == "ridge_cairn",
		"the resident's valid clue destination remains loadable from an ordinary save")
	reopened.free()
	await process_frame
	var absolute_directory := ProjectSettings.globalize_path(directory)
	for file_name: String in DirAccess.get_files_at(directory):
		DirAccess.remove_absolute(absolute_directory.path_join(file_name))
	DirAccess.remove_absolute(absolute_directory)

func _context_for(world: GladeWorld, resident_id: String) -> Dictionary:
	for context: Dictionary in world.perception(false):
		if context.get("id") == resident_id:
			return context
	return {}

func _check(condition: bool, label: String) -> void:
	checks += 1
	if condition:
		print("PASS ", label)
	else:
		failed += 1
		push_error("FAIL " + label)
