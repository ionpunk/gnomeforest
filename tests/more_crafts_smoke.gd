extends SceneTree

# Posy's winter flower (tended only in winter, blooms after six tendings) and Tobias mending the old
# ferry punt (eight planks) as personal crafts, with their ledger goals.

const WORLD := preload("res://scripts/world.gd")
const CALENDAR := preload("res://scripts/world_calendar.gd")

var failed := 0

func _initialize() -> void:
	await process_frame
	var directory := "user://more-crafts-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var world: GladeWorld = WORLD.new()
	root.add_child(world)
	world.open_world(directory, false)
	var posy: GladeResident = world._conversation_resident("posy")
	var tobias: GladeResident = world._conversation_resident("tobias")
	for actor in [posy, tobias]:
		actor.hunger = 10.0
		actor.intent = ""
		actor.until = 0
		actor.trail.clear()
	world.minute = 10 * 60
	check(not world._can_do(posy, "tend_winter_flower"), "Posy's winter flower waits for winter")
	check(world._can_do(tobias, "mend_punt") and not world._can_do(posy, "mend_punt"),
		"only Tobias mends the punt")
	check(not world._route_for_action(tobias, "mend_punt").is_empty(), "Tobias can walk to the old ferry dock")
	world.minute = CALENDAR.DAYS_PER_SEASON * 3 * WORLD.DAY + 10 * 60
	check(world._can_do(posy, "tend_winter_flower"), "in winter Posy may tend her flower")
	var verdict: Dictionary = world.goal_ledger.validate_proposal(world._goal_context(posy), {"goal": "posy.plant_a_winter_flower"})
	check(bool(verdict.ok), "her ledger goal is open in winter (%s)" % str(verdict.get("reason", "")))
	posy.spot = WORLD.LANDMARKS.burrowes_garden
	for i in 6:
		posy.intent = "tend_winter_flower"
		world._arrive(posy)
	check(world.craft_count("tend_winter_flower") == 6 and not world._can_do(posy, "tend_winter_flower"),
		"six tendings finish the flower")
	var bloomed := false
	for event: Dictionary in world.events:
		bloomed = bloomed or str(event.text).contains("first anyone has seen bloom")
	check(bloomed, "the bloom is recorded")
	tobias.spot = WORLD.LANDMARKS.ferry_dock
	tobias.intent = "mend_punt"
	world._arrive(tobias)
	check(world.craft_count("mend_punt") == 1, "a visit to the dock mends one plank")
	verdict = world.goal_ledger.validate_proposal(world._goal_context(tobias), {"goal": "tobias.mend_the_punt"})
	check(bool(verdict.ok), "Tobias's punt goal is open (%s)" % str(verdict.get("reason", "")))
	# Bio crafts (Kevin 2026-11-30): each owner may do theirs, nobody else may, and a visit adds one.
	var bio := {"sort_samples": "grum", "tally_frogs": "fen", "write_down_story": "hazel",
		"dry_remedy": "marigold", "sew_doll_clothes": "juni"}
	var goals := {"sort_samples": "grum.label_sample_stones", "tally_frogs": "fen.keep_the_frog_tally",
		"write_down_story": "hazel.write_down_a_story", "dry_remedy": "marigold.make_a_remedy",
		"sew_doll_clothes": "juni.sew_for_the_doll"}
	for action: String in bio:
		var owner: GladeResident = world._conversation_resident(bio[action])
		owner.hunger = 10.0
		owner.intent = ""
		owner.until = 0
		owner.trail.clear()
		var other: GladeResident = world._conversation_resident("wren")
		check(world._can_do(owner, action) and not world._can_do(other, action)
			and not world._route_for_action(owner, action).is_empty(), "%s alone may %s" % [owner.label, action])
		var target := world._habitat_target(owner, action)
		owner.spot = WORLD.LANDMARKS[target if not target.is_empty() else str(WORLD.ACTIONS[action][0])]
		owner.intent = action
		world._arrive(owner)
		check(world.craft_count(action) == 1, "%s's %s counts one" % [owner.label, action])
		var goal_verdict: Dictionary = world.goal_ledger.validate_proposal(world._goal_context(owner), {"goal": goals[action]})
		check(bool(goal_verdict.ok), "%s is open to %s (%s)" % [goals[action], owner.label, str(goal_verdict.get("reason", ""))])
	check(world.persist(), "save")
	world.free()
	var reopened: GladeWorld = WORLD.new()
	root.add_child(reopened)
	reopened.open_world(directory, false)
	check(reopened.craft_count("tend_winter_flower") == 6 and reopened.craft_count("mend_punt") == 1,
		"craft progress survives a reopen")
	reopened.free()
	print("More crafts smoke: %d failed" % failed)
	quit(1 if failed > 0 else 0)

func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failed += 1
		push_error("FAIL " + label)
