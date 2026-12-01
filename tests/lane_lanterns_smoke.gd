extends SceneTree

# Lane jar-lanterns: the jar-lantern posts on the homestead lanes stay dark unless a villager who
# carries a hand lantern walks to one after dusk and lights it. Lit posts glow until noon, and the
# night they were lit is saved.

const WORLD := preload("res://scripts/world.gd")

var failed := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	await process_frame
	var directory := "user://lane-lanterns-%d-%d" % [int(Time.get_unix_time_from_system() * 1000.0), randi()]
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var world: GladeWorld = WORLD.new()
	root.add_child(world)
	world.open_world(directory, false)
	var tobias := _actor(world, "tobias")
	var fen := _actor(world, "fen")
	for actor: GladeResident in [tobias, fen]:
		actor.hunger = 10.0
		actor.intent = ""
		actor.until = 0

	var feet := GladeVillage.lane_lantern_feet()
	check(feet.size() >= 3, "the lanes have jar-lantern posts (%d)" % feet.size())
	var reachable := 0
	for post: String in feet:
		if world._lane_lantern_cell(post) != null:
			reachable += 1
		else:
			print("unreachable post: ", post)
	check(reachable >= feet.size() - 1, "the posts can be walked up to (%d of %d)" % [reachable, feet.size()])

	world.minute = 21 * 60
	while world.inventory_count(tobias.id, WORLD.HAND_LANTERN) > 0:
		world.try_remove_inventory_item(tobias.id, WORLD.HAND_LANTERN)
	check(not world._can_do(tobias, "light_lane_lantern"), "without a hand lantern nobody lights the posts")
	world.try_add_inventory_item(tobias.id, WORLD.HAND_LANTERN)
	check(world._can_do(tobias, "light_lane_lantern"), "a villager with a hand lantern may light them after dusk")
	check(world.goal_ledger.validate_proposal(world._goal_context(tobias), {"goal": "core.light_the_lanes"}).ok,
		"the ledger goal to light the lanes is open")
	world.minute = 12 * 60
	check(not world._can_do(tobias, "light_lane_lantern"), "not in daylight")
	world.minute = 21 * 60

	# Tobias walks to the nearest post and lights it.
	var post := world._lane_lantern_target(tobias)
	check(not post.is_empty(), "there is a post to light")
	check(not world._route_for_action(tobias, "light_lane_lantern").is_empty() or world._cell(tobias.spot) == world._lane_lantern_approach[post],
		"there is a route to it")
	tobias.spot = world.map_grid.get_point_position(world._lane_lantern_approach[post])
	tobias.trail.clear()
	tobias.intent = "light_lane_lantern"
	world._arrive(tobias)
	check(world.lane_lantern_lit(post), "the post is lit (%s)" % tobias.last_action_result)
	check(str(world.events[0].text).contains("lit the jar-lantern post"), "the lighting is recorded (%s)" % str(world.events[0].text))
	check(world._lane_lantern_target(tobias) != post, "the next target is another post")
	var prop: GladeVillage.VillageProp
	for candidate in world.terrain.village.props:
		if candidate.prop_name == post:
			prop = candidate
	check(prop != null and prop.glow != null, "the post has a glow")
	world.terrain.village.set_lane_lanterns(world.lit_lane_lanterns(), 0.9)
	check(prop.glow.visible and prop.glow.energy > 0.0, "the lit post glows in the dark")

	# It is saved, and goes out at noon.
	world.persist()
	world.free()
	var reopened: GladeWorld = WORLD.new()
	root.add_child(reopened)
	reopened.open_world(directory, false)
	reopened.minute = 21 * 60 + 30
	check(reopened.lane_lantern_lit(post), "the lit post survives a save")
	reopened.minute = 36 * 60 + 30
	check(not reopened.lane_lantern_lit(post), "by the next noon it is out")
	reopened.free()
	print("lane_lanterns_smoke: %d failed" % failed)
	quit(1 if failed > 0 else 0)

func _actor(world: GladeWorld, id: String) -> GladeResident:
	for actor: GladeResident in world.cast:
		if actor.id == id:
			return actor
	check(false, "resident %s exists" % id)
	return null

func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failed += 1
		push_error("FAIL " + label)
