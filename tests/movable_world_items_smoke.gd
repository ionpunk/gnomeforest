extends SceneTree

const WORLD := preload("res://scripts/world.gd")

var failed := 0
var checks := 0

func _initialize() -> void:
	await process_frame
	var directory := ProjectSettings.globalize_path(
		"res://.development/movable-world-items-%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(directory)
	var world: GladeWorld = WORLD.new()
	root.add_child(world)
	world.open_world(directory, false)
	var pebble: GladeMovableItem = world._world_item("forest_pebble")
	var pebble_moved_by := ""
	check(pebble != null and pebble.owner == "forest"
		and world.terrain.movable_item_sprites["forest_pebble"].visible,
		"the forest-owned pebble uses a visible passable world item")
	check(not world.map_grid.is_point_solid(world._cell(pebble.position)),
		"the pebble starts on clear terrain")
	var home_to_lookout := world.map_grid.get_point_path(
		world._cell(GladeWorld.LANDMARKS.home), world._cell(GladeWorld.LANDMARKS.lookout))
	var home_to_pond := world.map_grid.get_point_path(
		world._cell(GladeWorld.LANDMARKS.home), world._cell(GladeWorld.LANDMARKS.pond_shore))
	var pebble_action := _available_push(world, "push_pebble_")
	check(not pebble_action.is_empty(), "inference can be offered a reachable pebble push")
	if not pebble_action.is_empty():
		var pebble_actor: GladeResident = pebble_action.actor
		var pebble_route: PackedVector2Array = world._route_for_action(pebble_actor, pebble_action.action)
		var pebble_plan: Dictionary = world._world_item_push_plan(pebble_actor, pebble_action.action)
		check(not pebble_route.is_empty() and not pebble_plan.is_empty(),
			"a proposed push routes the resident to a legal approach cell")
		var pebble_before := pebble.position
		var pebble_owner := pebble.owner
		var pebble_mover := pebble.last_moved_by
		var pebble_events := world.events.duplicate(true)
		var valid_journal_directory: String = world.journal.directory
		var blocked_path := _create_blocking_file(directory)
		world.journal.directory = blocked_path
		_apply_push(world, pebble_actor, pebble_action.action, pebble_plan)
		check(pebble.position == pebble_before and pebble.owner == pebble_owner
			and pebble.last_moved_by == pebble_mover and world.events == pebble_events,
			"a failed push save rolls back item state and its event")
		world.journal.directory = valid_journal_directory
		_apply_push(world, pebble_actor, pebble_action.action, pebble_plan)
		check(pebble.position != pebble_before and pebble.owner == pebble_owner
			and pebble.last_moved_by == pebble_actor.id,
			"the simulation applies the offered push and preserves item ownership")
		pebble_moved_by = pebble_actor.id
		var push_save: Dictionary = world.journal.read("world")
		check(push_save.world_items.forest_pebble.owner == pebble_owner
			and push_save.world_items.forest_pebble.last_moved_by == pebble_moved_by,
			"an inference push immediately saves ownership and mover state")
		check(world.map_grid.get_point_path(world._cell(GladeWorld.LANDMARKS.home),
			world._cell(GladeWorld.LANDMARKS.lookout)) == home_to_lookout
			and world.map_grid.get_point_path(world._cell(GladeWorld.LANDMARKS.home),
			world._cell(GladeWorld.LANDMARKS.pond_shore)) == home_to_pond,
			"moving a passable item leaves critical resident routes open")
	check(not world._is_movable_item_target_valid("forest_pebble", Vector2(344, 184)),
		"movable items cannot be placed on invalid water terrain")

	check(world.leave_visitor_acorn() and world._world_item("visitor_acorn").last_moved_by == "visitor",
		"the visitor can place an acorn and is recorded as its mover")
	check(not world._is_movable_item_target_valid("visitor_acorn", pebble.position),
		"movable items cannot be stacked on each other")
	check(world.move_visitor_acorn(Vector2(208, 224)), "the visitor can reposition the acorn safely")
	var acorn: GladeMovableItem = world._world_item("visitor_acorn")
	check(acorn.owner == "visitor" and acorn.last_moved_by == "visitor",
		"visitor movement retains the original owner and records the mover")
	var acorn_action := _available_push(world, "push_acorn_")
	check(not acorn_action.is_empty(), "the relocated acorn can be proposed to a resident")
	if not acorn_action.is_empty():
		var actor: GladeResident = acorn_action.actor
		var plan: Dictionary = world._world_item_push_plan(actor, acorn_action.action)
		actor.spot = plan.approach
		actor.position = plan.approach
		actor.trail.clear()
		actor.until = 0
		actor.intent = "rest"
		actor.hunger = 0.0
		var request := _context_for(world, actor.id)
		var action_index: int = request.offered_actions.find(acorn_action.action)
		var offered_goal: Dictionary = request.offered_goals[action_index]
		var request_position: Array = []
		for item_state: Dictionary in request.movable_items:
			if item_state.id == "visitor_acorn":
				request_position = item_state.position
				break
		check(offered_goal.activity == "push" and offered_goal.target == acorn_action.name,
			"inference receives an exact push goal for the visible acorn")
		check(not request_position.is_empty(), "the inference snapshot contains the current item state")
		var moved_to := Vector2(240, 216)
		check(world.move_visitor_acorn(moved_to), "the visitor can move the acorn while inference is pending")
		var intent_before := actor.intent
		world.apply_thoughts({actor.id: {"thought": "A small acorn rolls gently.",
			"goal": offered_goal}}, {actor.id: request.offered_actions}, {actor.id: request})
		# Decision ticks validate actions against the live world rather than the request snapshot, so a
		# stale push is either rejected or re-planned from the item's current cell. It never moves the
		# item by itself, and it never applies the stale position.
		var live_plan: Dictionary = world._world_item_push_plan(actor, acorn_action.action)
		check(acorn.position == moved_to and (actor.intent == intent_before
			or (actor.intent == acorn_action.action and not live_plan.is_empty()
			and (actor.trail.is_empty() or world._cell(actor.trail[-1]) == world._cell(live_plan.approach)))),
			"a response with stale item facts re-plans from the live item or is rejected, never moving it")
		var fresh_action := _available_push(world, "push_acorn_")
		check(not fresh_action.is_empty(), "the moved acorn remains eligible for a fresh proposal")
		if not fresh_action.is_empty():
			var fresh_actor: GladeResident = fresh_action.actor
			var fresh_plan: Dictionary = world._world_item_push_plan(fresh_actor, fresh_action.action)
			_apply_push(world, fresh_actor, fresh_action.action, fresh_plan)
			check(acorn.owner == "visitor" and acorn.last_moved_by == fresh_actor.id,
				"a validated resident push keeps visitor ownership and records the mover")

	var pebble_saved_position := world._world_item("forest_pebble").position
	var acorn_saved_position := world._world_item("visitor_acorn").position
	var acorn_moved_by := world._world_item("visitor_acorn").last_moved_by
	world.set_inference_available(false)
	for _i in 30:
		world.advance()
	check(world._world_item("forest_pebble").position == pebble_saved_position
		and world._world_item("visitor_acorn").position == acorn_saved_position,
		"unavailable inference does not trigger authored item moves")
	check(world.persist(), "moved world items save")
	var saved: Dictionary = world.journal.read("world")
	check(saved.world_items.forest_pebble.owner == "forest"
		and saved.world_items.visitor_acorn.owner == "visitor",
		"the save stores each item's owner with its position")
	world.free()

	var reopened: GladeWorld = WORLD.new()
	root.add_child(reopened)
	reopened.open_world(directory, false)
	check(reopened._world_item("forest_pebble").position == pebble_saved_position
		and reopened._world_item("visitor_acorn").position == acorn_saved_position
		and reopened._world_item("visitor_acorn").owner == "visitor"
		and reopened._world_item("forest_pebble").last_moved_by == pebble_moved_by
		and reopened._world_item("visitor_acorn").last_moved_by == acorn_moved_by,
		"item positions, owners, and movers survive save and reopen")
	reopened.free()

	var journal := GladeJournal.new()
	journal.directory = directory
	var legacy_save: Dictionary = journal.read("world")
	legacy_save.erase("world_items")
	legacy_save.erase("visitor_acorn_x")
	legacy_save.erase("visitor_acorn_y")
	legacy_save["has_visitor_acorn"] = true
	legacy_save["saved_at"] = Time.get_unix_time_from_system() + 1.0
	check(journal.write("world", legacy_save), "write a save from before movable item state")
	var legacy: GladeWorld = WORLD.new()
	root.add_child(legacy)
	legacy.open_world(directory, false)
	check(legacy._world_item("visitor_acorn").position == GladeWorld.VISITOR_ACORN_DEFAULT_POSITION
		and legacy._world_item("forest_pebble").position == GladeWorld.FOREST_PEBBLE_DEFAULT_POSITION,
		"old saves restore the legacy acorn and the current pebble default")
	legacy.free()

	for file_name: String in DirAccess.get_files_at(directory):
		DirAccess.remove_absolute(directory.path_join(file_name))
	DirAccess.remove_absolute(directory)
	print("Movable world item checks: %d passed, %d failed" % [checks - failed, failed])
	quit(1 if failed > 0 else 0)

func _available_push(world: GladeWorld, prefix: String) -> Dictionary:
	for actor: GladeResident in world.cast:
		for action: String in GladeWorld.MOVABLE_ITEM_PUSHES:
			if not action.begins_with(prefix) or not world._can_do(actor, action) \
					or not world._has_action_route(actor, action):
				continue
			var plan: Dictionary = world._world_item_push_plan(actor, action)
			if not plan.is_empty():
				return {"actor": actor, "action": action,
					"name": GladeWorld.MOVABLE_ITEM_PUSHES[action].name}
	return {}

func _context_for(world: GladeWorld, actor_id: String) -> Dictionary:
	for context: Dictionary in world.perception(false):
		if context.id == actor_id:
			return context
	return {}

func _apply_push(world: GladeWorld, actor: GladeResident, action: String, plan: Dictionary) -> void:
	actor.spot = plan.approach
	actor.position = plan.approach
	actor.trail.clear()
	actor.until = 0
	actor.intent = "rest"
	actor.hunger = 0.0
	var request := _context_for(world, actor.id)
	var action_index: int = request.offered_actions.find(action)
	if action_index < 0:
		return
	world.set_inference_available(true)
	world.apply_thoughts({actor.id: {"thought": "I gave the little item a gentle push.",
		"goal": request.offered_goals[action_index]}},
		{actor.id: request.offered_actions}, {actor.id: request})

func _create_blocking_file(directory: String) -> String:
	var path := directory.path_join("save-blocker")
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file != null:
		file.store_string("block journal directory creation")
		file.close()
	return path

func check(condition: bool, label: String) -> void:
	checks += 1
	if condition:
		return
	failed += 1
	push_error("FAIL " + label)
