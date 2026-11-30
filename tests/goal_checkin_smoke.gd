extends SceneTree

# Soft goal check-ins beyond weather and time (night falling, dawn for night residents, a friend
# coming by) and the chooser's continue hysteresis (a switching cost that grows with commitment).

const WORLD := preload("res://scripts/world.gd")

var failed := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	await process_frame
	_check_pure()
	var directory := "user://goal-checkin-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var world: GladeWorld = WORLD.new()
	root.add_child(world)
	world.open_world(directory, false)
	world.goal_checkin_on_weather = true  # the "On events" setting
	world.weather_changed = {}
	world.goal_checkin_minutes = 0
	_check_night(world)
	_check_friend(world)
	_check_continue_weight(world)
	world.free()
	print("Goal check-in smoke: %d failed" % failed)
	quit(1 if failed > 0 else 0)

func _actor(world: GladeWorld, id: String) -> GladeResident:
	for actor: GladeResident in world.cast:
		if actor.id == id:
			return actor
	check(false, "resident %s exists" % id)
	return null

func _check_pure() -> void:
	var day := GladeWorld.DAY
	check(GladeWorld.crossed_minute_of_day(1190, 1200, 1200), "reaching 20:00 counts as crossing it")
	check(not GladeWorld.crossed_minute_of_day(1200, 1300, 1200), "starting at 20:00 does not cross it again")
	check(GladeWorld.crossed_minute_of_day(day * 3 + 1000, day * 4 + 100, 1200), "crossing works across midnight")
	check(not GladeWorld.crossed_minute_of_day(500, 400, 1200), "a clock that went backwards crosses nothing")
	check(GladeWorld.continue_weight(0.0) > 1.0, "continue always carries a switching cost")
	check(GladeWorld.continue_weight(1.0) > GladeWorld.continue_weight(0.5) * 1.2,
		"the switching cost grows with the share of the goal already done")
	var options := [{"id": "continue", "weight": 3.0}, {"id": "forage"}]
	var weighted := GladeChooser.weigh([0.4, 0.6], options)
	check(float(weighted[0]) > float(weighted[1]) and absf(float(weighted[0]) + float(weighted[1]) - 1.0) < 1e-6,
		"a weighted continue beats an option the model only narrowly preferred, and the shares sum to one")
	check(GladeChooser.weigh([0.4, 0.6], [{"id": "a"}, {"id": "b"}]) == [0.4, 0.6], "unweighted options are unchanged")
	check(GladeChooser.weigh([1.0, 0.0], [{"id": "a", "weight": 0.0}, {"id": "b"}]) == [1.0, 0.0],
		"an all-zero weighting keeps the model's shares")

func _check_night(world: GladeWorld) -> void:
	var hazel := _actor(world, "hazel")
	var state := {"goal": "x", "done": [], "started": 1100}
	world.goal_checked_at.erase("hazel")
	world.minute = 1150
	check(world._goal_checkin_reason(hazel, state).is_empty(), "no check-in before nightfall")
	world.minute = 1210
	check(world._goal_checkin_reason(hazel, state) == "night fell", "a day resident's goal pauses when night falls")
	world.goal_checked_at["hazel"] = 1210
	world.minute = 1260
	check(world._goal_checkin_reason(hazel, state).is_empty(), "night falls once per check")
	world.goal_checked_at.erase("hazel")
	world.goal_checkin_on_weather = false
	check(world._goal_checkin_reason(hazel, state).is_empty(), "with On events off, nightfall is no check-in")
	world.goal_checkin_on_weather = true
	var owl := _actor(world, "owl")
	if owl != null:
		var owl_state := {"goal": "x", "done": [], "started": GladeWorld.DAY + 300}
		world.goal_checked_at.erase("owl")
		world.minute = GladeWorld.DAY + 1210
		check(world._goal_checkin_reason(owl, owl_state) != "night fell", "night is not news to the owl")
		world.minute = GladeWorld.DAY * 2 + 370
		owl_state.started = GladeWorld.DAY + 1300
		check(world._goal_checkin_reason(owl, owl_state) == "dawn came", "a night resident's goal pauses at dawn")

func _check_friend(world: GladeWorld) -> void:
	var marigold := _actor(world, "marigold")
	var posy := _actor(world, "posy")
	var grum := _actor(world, "grum")
	world.minute = GladeWorld.DAY * 5 + 600
	var state := {"goal": "x", "done": [], "started": world.minute}
	world.goal_checked_at.erase("marigold")
	marigold.relationships[posy.id] = 4
	posy.relationships[marigold.id] = 4
	marigold.relationships[grum.id] = 0
	grum.relationships[marigold.id] = 0
	for peer: GladeResident in world.cast:
		if peer != marigold and peer.spot.distance_to(marigold.spot) <= GladeWorld.FRIEND_NEAR_DISTANCE:
			peer.spot = marigold.spot + Vector2(4000, 4000)
	world._goal_friends_near.erase("marigold")
	check(world._goal_checkin_reason(marigold, state).is_empty(), "the first step boundary only notes who is near")
	grum.spot = marigold.spot + Vector2(20, 0)
	check(world._goal_checkin_reason(marigold, state).is_empty(), "a neighbour who is not a friend is no reason to pause")
	posy.spot = marigold.spot + Vector2(30, 0)
	var reason := world._goal_checkin_reason(marigold, state)
	check(reason == "%s came by" % posy.label, "a friend coming close pauses the goal (%s)" % reason)
	check(world._goal_checkin_reason(marigold, state).is_empty(), "a friend who stays near is news only once")

func _check_continue_weight(world: GladeWorld) -> void:
	var hazel := _actor(world, "hazel")
	var goal_id := ""
	for id: String in world.goal_ledger.goals:
		var goal: Dictionary = world.goal_ledger.goals[id]
		if (goal.steps as Array).size() >= 2 and str(goal.get("owner", "")).is_empty():
			goal_id = id
			break
	check(not goal_id.is_empty(), "the ledger has a multi-step goal to continue")
	world.goal_progress.residents["hazel"] = {"goal": goal_id, "done": [], "started": world.minute,
		"failures": 0, "commitment": 0.5}
	world.goal_checkin_due["hazel"] = "a while has passed"
	var option: Dictionary = world._continue_option(hazel)
	check(option.get("kind") == "continue" and is_equal_approx(float(option.get("weight", 0.0)),
		GladeWorld.continue_weight(0.5)), "the continue option carries the commitment weight")
	world.goal_checkin_due.erase("hazel")
	world.goal_progress.residents.erase("hazel")

func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failed += 1
		push_error("FAIL " + label)
