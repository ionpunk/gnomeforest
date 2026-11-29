extends SceneTree

const WORLD := preload("res://scripts/world.gd")
const APPROACH_CELLS := [Vector2i(0, -7), Vector2i(7, 0), Vector2i(0, 7),
	Vector2i(-7, 0), Vector2i(7, -7), Vector2i(7, 7), Vector2i(-7, 7), Vector2i(-7, -7)]

var checks := 0
var failed := 0

func _initialize() -> void:
	await process_frame
	await _check_visitor_tree_rustle_response()
	print("Visitor tree rustle smoke: %d passed, %d failed" % [checks - failed, failed])
	quit(1 if failed > 0 else 0)

func _check_visitor_tree_rustle_response() -> void:
	var directory := _directory("visitor-tree-rustle")
	var world := _open_world(directory)
	world.inference_available = false
	var rabbit: GladeResident = world._conversation_resident("pip")
	var tree := _reachable_tree_approach(world, rabbit)
	_check(not tree.is_empty(), "a walkable approach exists beside an existing tree")
	if tree.is_empty():
		world.free()
		await _cleanup(directory)
		return
	var tree_position: Vector2 = tree.position
	rabbit.spot = tree.approach
	rabbit.position = tree.approach
	rabbit.trail.clear()
	rabbit.intent = ""
	var far_resident: GladeResident = world._conversation_resident("bramble")
	far_resident.spot = Vector2(world.map_grid.region.end - Vector2i(2, 2)) * 8.0
	far_resident.position = far_resident.spot
	var feedback: GladePropFeedback = world.terrain.prop_feedback
	_check(feedback.interact_at(tree_position, &"visitor"),
		"a visitor touch of a tree emits the disturbance signal")
	_check(world.visitor_tree_rustle.get("sequence", 0) == 1
		and world._visitor_tree_rustle_is_active(), "the world records a fresh, expiring rustle")
	var first_context := _resident_context(world, "pip")
	_check(first_context.get("visitor_disturbance", {}).get("kind", "") == "tree_rustle"
		and first_context.get("offered_actions", []).has("notice_rustle")
		and first_context.get("offered_goals", []).has({"activity": "notice_rustle",
			"target": "shaken_tree_1"}),
		"nearby inference context offers one grounded pause toward the rustling tree")
	var pip_context := _resident_context(world, "bramble")
	_check(not pip_context.get("offered_actions", []).has("notice_rustle")
		and pip_context.get("visitor_disturbance", {}).is_empty(),
		"residents outside the nearby radius receive no disturbance response")
	var offline_intent := rabbit.intent
	world.advance()
	_check(rabbit.intent == offline_intent,
		"an unavailable model does not trigger an authored reaction")

	var first_request := world._thought_situation(rabbit)
	first_request["offered_actions"] = first_context.get("offered_actions", []).duplicate()
	var first_goal := _goal_for(first_context, "notice_rustle")
	await create_timer(0.4).timeout
	_check(feedback.interact_at(tree_position, &"visitor"),
		"a later visitor touch creates a new disturbance after the prop cooldown")
	var intent_before_stale_reply := rabbit.intent
	world.apply_thoughts({"pip": {"thought": "I heard that rustle.", "goal": first_goal}},
		{"pip": first_context.get("offered_actions", [])}, {"pip": first_request})
	_check(rabbit.intent == intent_before_stale_reply
		and int(world.visitor_tree_rustle.sequence) == 2,
		"a delayed reply for an earlier tree touch is rejected")

	var current_context := _resident_context(world, "pip")
	var current_request := world._thought_situation(rabbit)
	current_request["offered_actions"] = current_context.get("offered_actions", []).duplicate()
	world.apply_thoughts({"pip": {"thought": "That tree made a soft rustling sound.",
		"goal": _goal_for(current_context, "notice_rustle")}},
		{"pip": current_context.get("offered_actions", [])}, {"pip": current_request})
	for step in 100:
		if bool(world.visitor_tree_rustle.get("handled", false)):
			break
		world.advance()
	_check(bool(world.visitor_tree_rustle.get("handled", false))
		and rabbit.intent == "notice_rustle"
		and world.events.front().text == "Fluffy paused to listen after a nearby tree rustled.",
		"a current inference proposal routes Fluffy to a safe approach and resolves once")
	_check(not _resident_context(world, "pip").get("offered_actions", []).has("notice_rustle"),
		"the same disturbance cannot prompt a second response")
	_check(world.persist(), "the handled disturbance and resident response save")
	world.free()

	var reopened := _open_world(directory)
	var restored_rabbit: GladeResident = reopened._conversation_resident("pip")
	_check(bool(reopened.visitor_tree_rustle.get("handled", false))
		and restored_rabbit.visitor_disturbance_sequence == 2
		and not _resident_context(reopened, "pip").get("offered_actions", []).has("notice_rustle"),
		"save/reopen preserves the one-response limit")
	var restored_feedback: GladePropFeedback = reopened.terrain.prop_feedback
	_check(restored_feedback.interact_at(tree_position, &"visitor")
		and int(reopened.visitor_tree_rustle.sequence) == 3
		and reopened.visitor_tree_rustle.get("handled", true) == false,
		"a separate visitor touch permits one new response")
	reopened.minute = maxi(reopened.minute, restored_rabbit.until)
	_check(_resident_context(reopened, "pip").get("offered_actions", []).has("notice_rustle"),
		"a new response is offered after the short pause cooldown")
	reopened.minute = int(reopened.visitor_tree_rustle.expires_at) + 1
	_check(not reopened._visitor_tree_rustle_is_active()
		and not _resident_context(reopened, "pip").get("offered_actions", []).has("notice_rustle"),
		"an unhandled rustle expires and clears its response opportunity")
	_check(reopened.persist(), "the expired event saves through the existing world journal")
	var legacy := reopened.journal.read("world")
	legacy.erase("visitor_tree_rustle")
	_check(reopened.journal.write("world", legacy), "a legacy-shaped save can still be written")
	reopened.free()
	var restored_legacy := _open_world(directory)
	_check(restored_legacy.visitor_tree_rustle.is_empty(),
		"legacy saves without visitor disturbance data restore safely")
	restored_legacy.free()
	await _cleanup(directory)

func _resident_context(world: GladeWorld, identity: String) -> Dictionary:
	for entry: Dictionary in world.perception(false):
		if entry.get("id", "") == identity:
			return entry
	return {}

func _goal_for(context: Dictionary, activity: String) -> Dictionary:
	for goal: Dictionary in context.get("offered_goals", []):
		if goal.get("activity", "") == activity:
			return goal
	return {}

func _reachable_tree_approach(world: GladeWorld, actor: GladeResident) -> Dictionary:
	var best := {}
	var best_steps := 2147483647
	for prop: Dictionary in world.terrain.prop_feedback.props:
		if prop.get("kind") != &"tree":
			continue
		var pivot: Node2D = prop.pivot
		var tree_position: Vector2 = pivot.position
		var center := world._cell(tree_position)
		for offset: Vector2i in APPROACH_CELLS:
			var target := center + offset
			if not world.map_grid.region.has_point(target) or world.map_grid.is_point_solid(target):
				continue
			var point := Vector2(target) * 8.0
			if point.distance_to(tree_position) > 96.0:
				continue
			var route: PackedVector2Array = world.map_grid.get_point_path(
				world._cell(actor.spot), target)
			if not route.is_empty() and route.size() < best_steps:
				best = {"position": tree_position, "approach": route[route.size() - 1]}
				best_steps = route.size()
	return best

func _open_world(directory: String) -> GladeWorld:
	var world: GladeWorld = WORLD.new()
	world.journal.directory = directory
	root.add_child(world)
	world.open_world(directory, false)
	world.set_process(false)
	return world

func _directory(label: String) -> String:
	var directory := ProjectSettings.globalize_path("res://.development/%s-%d" % [label, Time.get_ticks_usec()])
	DirAccess.make_dir_recursive_absolute(directory)
	return directory

func _cleanup(directory: String) -> void:
	for file in DirAccess.get_files_at(directory):
		DirAccess.remove_absolute(directory.path_join(file))
	DirAccess.remove_absolute(directory)

func _check(condition: bool, label: String) -> void:
	checks += 1
	if condition:
		print("PASS ", label)
	else:
		failed += 1
		push_error("FAIL " + label)
