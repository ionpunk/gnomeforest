extends SceneTree

const GLADE := preload("res://glade.tscn")
const HABITATS := {
	"scratchy": ["Scratchy", "cat", "Birch grove", "birch_shelter", "birch_trail", 720],
	"wolfy": ["Wolfy", "wolf", "Rocky Ridge", "ridge_shelter", "ridge_cairn", 1140],
	"rowan": ["Rowan", "fox", "Berry Thicket", "thicket_shelter", "thicket_path", 1140],
}
var failures := 0

func _initialize() -> void:
	await process_frame
	var directory := "user://habitat-residents-smoke-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var journal := GladeJournal.new()
	journal.directory = directory
	check(journal.write("world", {
		"minute": GladeWorld.START, "visits": 3, "saved_at": Time.get_unix_time_from_system() + 3600.0,
		"actors": {"himp": {"x": 144, "y": 120, "intent": "", "until": 0,
			"hunger": 53, "thought": "The garden is quiet."}}
	}), "write a legacy save with no new residents")
	var glade := GLADE.instantiate()
	glade.settings_file.directory = directory
	root.add_child(glade)
	var world: GladeWorld = glade.world
	world.set_process(false)
	check(world.visits == 4 and world.cast[0].thought == "The garden is quiet."
		and world.cast[0].hunger == 53.0, "existing character and visit data load")
	glade._request_thoughts()
	check(glade.brain.active_source == "Unavailable" and not world.inference_available,
		"offline play reports unavailable inference")
	for tick in 140:
		world.advance()
	for id: String in HABITATS:
		_check_resident(world, id)
	var wolfy := world.get_node("Wolfy") as GladeResident
	var rowan := world.get_node("Rowan") as GladeResident
	check(wolfy.relationships.get("rowan") == 1 and rowan.relationships.get("wolfy") == 1,
		"the legacy save gains the documented reciprocal familiarity")
	check(world.persist(), "save the expanded cast")
	glade.free()
	var reopened := GladeWorld.new()
	root.add_child(reopened)
	reopened.open_world(directory, false)
	for id: String in HABITATS:
		var data: Array = HABITATS[id]
		var resident := reopened.get_node(data[0]) as GladeResident
		check(resident.goal_target == data[4] and resident.thought == "I'll watch my trail for a while."
			and resident.trail.back() == GladeWorld.LANDMARKS[data[4]], "%s's thought and active route survive reopen" % data[0])
	check(reopened.get_node("Wolfy").relationships.rowan == 1,
		"reopening doesn't increase starting familiarity")
	reopened.free()
	print("Habitat residents smoke: %d failed" % failures)
	quit(1 if failures else 0)

func _check_resident(world: GladeWorld, id: String) -> void:
	var data: Array = HABITATS[id]
	var resident := world.get_node(data[0]) as GladeResident
	var home: Vector2 = GladeWorld.LANDMARKS[data[3]]
	var patrol: Vector2 = GladeWorld.LANDMARKS[data[4]]
	var portrait := resident.portrait_texture().get_image()
	check(resident.id == id and resident.species == data[1] and resident.spot == home
		and world.terrain.region_name_at(home) == data[2] and resident.thought.is_empty()
		and resident.intent.is_empty(), "%s loads in its own habitat and waits offline" % resident.label)
	var alpha_bounds := portrait.get_used_rect()
	check(portrait.get_size() == Vector2i(32, 32) and alpha_bounds.has_area()
		and alpha_bounds.position.x > 0 and alpha_bounds.position.y > 0
		and alpha_bounds.end.x < 32 and alpha_bounds.end.y < 32,
		"%s has a complete native sprite with clear margin" % resident.label)
	world.minute = 720
	check(world._model_schedule_allows(resident, "survey_habitat") == (id == "scratchy"),
		"%s uses its authored daylight schedule" % resident.label)
	world.minute = data[5]
	var perception := world.perception(false)
	var context: Dictionary = perception.filter(func(entry: Dictionary) -> bool:
		return entry.id == id).front()
	check(context.character.home == GladeWorld.THOUGHT_LANDMARK_NAMES[data[3]]
		and context.offered_goals.has({"activity": "survey_habitat", "target": data[4]})
		and context.offered_goals.has({"activity": "den", "target": data[3]})
		and not context.offered_actions.has("graze") and not context.relationships.is_empty(),
		"%s gets its own home, patrol and relationships in the model context" % resident.label)
	var social_route := world._route_for_action(resident, "social")
	check(social_route.size() > 1
		and social_route[-1].distance_to(GladeWorld.LANDMARKS.stump) <= 20.0,
		"%s can reach a place at the shared stump" % resident.label)
	var offers := {id: context.offered_actions}
	world.apply_thoughts({id: {"goal": {"activity": "survey_habitat", "target": "pond_water"}}}, offers)
	check(resident.intent.is_empty(), "%s rejects a patrol to an unoffered target" % resident.label)
	var patrol_cell := world._cell(patrol)
	world.map_grid.set_point_solid(patrol_cell, true)
	world.apply_thoughts({id: {"action": "survey_habitat"}}, offers)
	check(resident.intent.is_empty(), "%s rechecks a blocked model destination" % resident.label)
	world.map_grid.set_point_solid(patrol_cell, false)
	var count := world.apply_thoughts({id: {"action": "survey_habitat",
		"thought": "I'll watch my trail for a while."}}, offers)
	check(count == 1 and resident.goal_target == data[4] and not resident.trail.is_empty()
		and resident.trail.back() == patrol, "%s accepts a grounded patrol proposal" % resident.label)

func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failures += 1
		push_error("FAIL " + label)
