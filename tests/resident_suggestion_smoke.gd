extends SceneTree

const WORLD := preload("res://scripts/world.gd")
const SUGGESTION := preload("res://scripts/resident_suggestion.gd")

var failed := 0
var checks := 0

func _initialize() -> void:
	await process_frame
	_check_resolver()
	await _check_schedule_policy_and_boundaries()
	await _check_revalidation_and_diurnal_compatibility()
	_check_unreachable_goals()
	_check_world_application_and_save()
	_check_companion_preference()
	print("Resident suggestion checks: %d passed, %d failed" % [checks - failed, failed])
	quit(1 if failed > 0 else 0)

func _check_resolver() -> void:
	var offered: Array = ["brook", "pond_play", "social"]
	check(SUGGESTION.action_for({"action": "pond_play"}, offered, WORLD.ACTIONS) == "pond_play",
		"an offered legacy action id resolves")
	check(SUGGESTION.action_for({"goal": {"activity": "play", "target": "pond_shore"}}, offered, WORLD.ACTIONS) == "pond_play",
		"a matching activity and target resolve to the offered pond goal")
	check(SUGGESTION.action_for({"goal": {"activity": "play", "target": "marsh"}}, offered, WORLD.ACTIONS).is_empty(),
		"an invented target is rejected")
	check(SUGGESTION.action_for({"goal": {"activity": "visit", "target": "pond_shore"}}, offered, WORLD.ACTIONS).is_empty(),
		"an unknown activity is rejected")
	check(SUGGESTION.action_for({"action": "garden"}, offered, WORLD.ACTIONS).is_empty(),
		"a known but unoffered action is rejected")
	check(SUGGESTION.action_for({"goal": ["play", "pond_shore"]}, offered, WORLD.ACTIONS).is_empty(),
		"a malformed goal is rejected")

func _check_world_application_and_save() -> void:
	var directory := ProjectSettings.globalize_path("res://.development/resident-suggestion-%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(directory)
	var world := WORLD.new()
	root.add_child(world)
	world.open_world(directory, false)
	var moss = world._conversation_resident("moss")
	world.minute = 14 * 60
	moss.hunger = 20.0
	moss.trail.clear()
	moss.intent = "marsh"
	var bond_before := world._bond_score(world._conversation_resident("pip"), moss)
	world.apply_thoughts({"moss": {"thought": "The pond shines softly.",
		"goal": {"activity": "play", "target": "pond_shore"}}},
		{"moss": ["pond_play"]})
	check(moss.intent == "pond_play" and moss.goal_activity == "play" and moss.goal_target == "pond_shore"
		and not moss.trail.is_empty(), "the validated named goal updates the offline route")
	check(moss.thought == "The pond shines softly.", "accepted goal thoughts remain attached to the resident")
	# A resident already walking a route is not offered a new decision, so the invalid goal is
	# tested once Moss is idle again with a current route of her own.
	moss.trail.clear()
	moss.until = world.minute - 1
	moss.intent = "marsh"
	moss.goal_activity = ""
	moss.goal_target = ""
	world.apply_thoughts({"moss": {"thought": "An invalid idea.",
		"goal": {"activity": "play", "target": "secret_grotto"}}}, {"moss": ["pond_play"]})
	check(moss.intent == "marsh" and moss.goal_target.is_empty() and moss.trail.is_empty()
		and moss.thought == "An invalid idea.",
		"invalid goals can still provide text but cannot replace the valid route")
	world.apply_thoughts({"moss": {"thought": "The pond shines again.",
		"goal": {"activity": "play", "target": "pond_shore"}}}, {"moss": ["pond_play"]})
	check(moss.intent == "pond_play" and moss.goal_target == "pond_shore",
		"the valid named goal is accepted again once Moss is idle")
	check(world._bond_score(world._conversation_resident("pip"), moss) == bond_before,
		"a model suggestion cannot directly change a resident relationship")
	check(world.persist(), "save the accepted named resident goal")
	world.free()
	var reopened := WORLD.new()
	root.add_child(reopened)
	reopened.open_world(directory, false)
	check(reopened._conversation_resident("moss").goal_activity == "play" and reopened._conversation_resident("moss").goal_target == "pond_shore"
		and reopened._conversation_resident("moss").intent == "pond_play", "the accepted goal survives save and reopen")
	reopened.free()
	for path_name in DirAccess.get_files_at(directory):
		DirAccess.remove_absolute(directory.path_join(path_name))
	DirAccess.remove_absolute(directory)

func _check_companion_preference() -> void:
	var directory := "user://resident-companion-preference-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var world: GladeWorld = WORLD.new()
	root.add_child(world)
	world.open_world(directory, false)
	var hazel: GladeResident = world._conversation_resident("hazel")
	world.minute = 12 * 60
	hazel.relationships["pip"] = 1
	world._conversation_resident("pip").relationships["hazel"] = 1
	var offered := _offered_actions(world, "hazel")
	check(offered.has("social"), "the daytime resident is offered an eligible social goal")
	var bond_before := world._bond_score(hazel, world._conversation_resident("pip"))
	var event_count := world.events.size()
	world.apply_thoughts({"hazel": {"thought": "I hope Pip comes by.",
		"goal": {"activity": "social", "target": "stump", "preferred_companion": "pip"}}},
		{"hazel": offered})
	check(hazel.intent == "social" and hazel.preferred_companion_id == "pip",
		"a valid offered social goal accepts a known eligible companion preference")
	check(world._bond_score(hazel, world._conversation_resident("pip")) == bond_before and world.events.size() == event_count,
		"a preference proposal alone changes neither bonds nor events")
	for peer_id: String in ["hazel", "unknown", "ripple", "bramble"]:
		var invalid_goal := {"thought": "A quiet visit.",
			"goal": {"activity": "social", "target": "stump", "preferred_companion": peer_id}}
		# Hazel is walking to the stump from the accepted goal; make her idle so a new decision applies.
		hazel.trail.clear()
		hazel.until = world.minute - 1
		world.apply_thoughts({"hazel": invalid_goal}, {"hazel": offered})
		check(hazel.preferred_companion_id.is_empty(),
			"self, unknown, and non-resident peers are ignored (%s)" % peer_id)
	hazel.preferred_companion_id = "pip"
	check(world.persist(), "the pending preference saves before a real meeting")
	world.free()
	var reopened: GladeWorld = WORLD.new()
	root.add_child(reopened)
	reopened.open_world(directory, false)
	check(reopened._conversation_resident("hazel").preferred_companion_id == "pip",
		"the pending companion preference survives an actual save and reopen")
	reopened.free()
	for path_name in DirAccess.get_files_at(directory):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(directory).path_join(path_name))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(directory))
	await process_frame

func _check_schedule_policy_and_boundaries() -> void:
	var world := _open_world("schedule-policy")
	var owl: GladeResident = world.get_node("Sable")
	# No authored schedule: offers depend on the world, never on the clock.
	world.minute = 5 * 60 + 59
	var early_offers := _offered_actions(world, "owl")
	for hour in [6, 12, 18, 22]:
		world.minute = hour * 60
		var hour_offers := _offered_actions(world, "owl")
		check(hour_offers.has("den") and hour_offers.has("forage"),
			"Sable is offered rest and foraging at %02d:00: the clock does not gate offers" % hour)
	check(early_offers.has("den") and early_offers.has("forage") and early_offers.has("social"),
		"Sable is offered rest, foraging and social actions at any hour")
	world.minute = 12 * 60
	var hazel: GladeResident = world._conversation_resident("hazel")
	var expected_diurnal: Array[String] = []
	var talk_offers: Array[String] = world._talk_offers(hazel)
	for action: String in WORLD.ACTIONS:
		if action.begins_with(WORLD.TALK_PREFIX) and not talk_offers.has(action):
			continue  # only the closest few people are offered
		if world._can_do(hazel, action):
			expected_diurnal.append(action)
	check(_offered_actions(world, "hazel") == expected_diurnal,
		"diurnal offers remain exactly the existing eligible action set")
	world.free()
	await process_frame

func _check_revalidation_and_diurnal_compatibility() -> void:
	var world := _open_world("schedule-revalidation")
	var owl: GladeResident = world.get_node("Sable")
	var hazel: GladeResident = world._conversation_resident("hazel")
	world.minute = 22 * 60
	var night_offers: Array = _offered_actions(world, "owl")
	check(night_offers.has("social") and night_offers.has("forage"),
		"night perception offers current state-valid owl actions")
	owl.intent = ""
	owl.goal_target = ""
	owl.trail.clear()
	world.apply_thoughts({"owl": {"thought": "The forest is quiet.", "action": "social"}},
		{"owl": night_offers})
	check(owl.intent == "social" and owl.goal_target == "stump" and not owl.trail.is_empty()
		and world.map_grid.get_point_path(world._cell(owl.spot),
			world._cell(WORLD.LANDMARKS.stump + Vector2(8 * world.cast.find(owl), 0))).size() > 1,
		"a valid 22:00 owl suggestion creates a reachable social route")
	owl.intent = "fern"
	owl.goal_target = "fern"
	owl.trail.clear()
	world.minute = 12 * 60
	world.apply_thoughts({"owl": {"thought": "Maybe the stump.", "action": "social"}},
		{"owl": night_offers})
	check(owl.intent == "social" and not owl.trail.is_empty(),
		"a model-chosen social action starts in daytime too: only the world validates it")
	var day_offers: Array = _offered_actions(world, "owl")
	owl.intent = ""
	owl.goal_target = ""
	owl.trail.clear()
	var owl_context: Dictionary = world.perception(false).filter(
		func(context: Dictionary) -> bool: return context.id == "owl")[0]
	var nest_goal := {"activity": "den", "target": "deep_forest_nest"}
	check(owl_context.offered_goals.has(nest_goal),
		"daytime owl perception offers the actual nest target")
	world.apply_thoughts({"owl": {"thought": "Time for a rest.", "goal": {"activity": "den", "target": "den"}}},
		{"owl": day_offers})
	check(owl.intent.is_empty(), "the ordinary den target never redirects Sable")
	world.apply_thoughts({"owl": {"thought": "Time for a quiet rest.", "goal": nest_goal}},
		{"owl": day_offers})
	check(owl.intent == "den" and owl.goal_target == "deep_forest_nest" and not owl.trail.is_empty()
		and world.map_grid.get_point_path(world._cell(owl.spot), world._cell(owl.nest)).size() > 1,
		"a compatible daytime rest suggestion routes Sable to her nest")
	owl.intent = "fern"
	owl.goal_target = "fern"
	owl.trail.clear()
	check(day_offers.has("forage"), "foraging stays offered by day: no schedule forbids it")
	world.apply_thoughts({"owl": {"thought": "Malformed goal.", "action": ["social"],
		"goal": {"activity": ["social"], "target": "stump"}}}, {"owl": day_offers})
	check(owl.intent == "fern" and owl.trail.is_empty(),
		"malformed model suggestions cannot replace a valid route")
	world.minute = 22 * 60
	var forage_offers: Array = _offered_actions(world, "owl")
	owl.intent = "fern"
	owl.goal_target = "fern"
	owl.trail.clear()
	world.foods.berries = 0
	world.apply_thoughts({"owl": {"thought": "The berries are gone.", "action": "forage"}},
		{"owl": forage_offers})
	check(owl.intent == "fern" and owl.trail.is_empty(),
		"revalidation rejects a stale forage offer after berry stock is depleted")
	world.minute = 12 * 60
	var hazel_offers: Array = _offered_actions(world, "hazel")
	hazel.intent = ""
	hazel.trail.clear()
	world.apply_thoughts({"hazel": {"thought": "The garden needs care.", "action": "garden"}},
		{"hazel": hazel_offers})
	check(hazel.intent == "garden" and not hazel.trail.is_empty(),
		"an eligible diurnal resident suggestion still routes normally")
	world.minute = 22 * 60
	hazel.intent = "fern"
	hazel.trail.clear()
	world.apply_thoughts({"hazel": {"thought": "A late garden visit.", "action": "garden"}},
		{"hazel": ["garden"]})
	check(hazel.intent == "garden" and not hazel.trail.is_empty(),
		"a diurnal resident's model action is accepted at night when the world can do it")
	world.free()
	await process_frame

func _check_unreachable_goals() -> void:
	var world := _open_world("unreachable-goal")
	world.minute = 14 * 60
	var moss: GladeResident = world._conversation_resident("moss")
	moss.hunger = 20.0
	moss.intent = "marsh"
	moss.trail.clear()
	var pond_cell: Vector2i = world._cell(WORLD.LANDMARKS.pond_shore)
	check(_offered_actions(world, "moss").has("pond_play"),
		"a reachable pond recreation goal is offered")
	world.map_grid.set_point_solid(pond_cell, true)
	check(not _offered_actions(world, "moss").has("pond_play"),
		"an unreachable pond recreation goal is omitted")
	world.apply_thoughts({"moss": {"thought": "The pond looks inviting.",
		"goal": {"activity": "play", "target": "pond_shore"}}}, {"moss": ["pond_play"]})
	check(moss.intent == "marsh" and moss.goal_target.is_empty() and moss.trail.is_empty(),
		"a forged unreachable goal cannot replace the resident's current route")
	world._choose(moss, "pond_play")
	check(moss.intent == "marsh", "an unreachable destination cannot complete an action in place")
	world.map_grid.set_point_solid(pond_cell, false)
	world.free()

func _open_world(label: String) -> GladeWorld:
	var directory := "user://resident-policy-%s-%d" % [label, Time.get_ticks_usec()]
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var world: GladeWorld = WORLD.new()
	root.add_child(world)
	world.open_world(directory, false)
	return world

func _offered_actions(world: GladeWorld, resident_id: String) -> Array:
	for context: Dictionary in world.perception(false):
		if context.get("id") == resident_id:
			return context.get("offered_actions", [])
	return []

func _same_actions(actual: Array, expected: Array) -> bool:
	var actual_sorted: Array = actual.duplicate()
	var expected_sorted: Array = expected.duplicate()
	actual_sorted.sort()
	expected_sorted.sort()
	return actual_sorted == expected_sorted

func check(condition: bool, label: String) -> void:
	checks += 1
	if condition:
		print("PASS ", label)
	else:
		failed += 1
		push_error("FAIL " + label)
