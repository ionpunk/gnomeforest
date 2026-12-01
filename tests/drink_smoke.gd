extends SceneTree

# Drinking: thirst used to rise with no way down. A thirsty resident is offered "drink", routed to
# the nearest reachable water (brook, pond shore, ferry dock, Lanternfold well, Burrowes rain barrel),
# and drinking there lowers thirst. The ledger has a matching core goal.

const WORLD := preload("res://scripts/world.gd")

var failed := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	await process_frame
	var directory := "user://drink-%d-%d" % [int(Time.get_unix_time_from_system() * 1000.0), randi()]
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var world: GladeWorld = WORLD.new()
	root.add_child(world)
	world.open_world(directory, false)
	var marigold := _actor(world, "marigold")
	var alder := _actor(world, "alder")
	for actor: GladeResident in [marigold, alder]:
		actor.hunger = 10.0

	marigold.needs["thirst"] = 10.0
	check(not world._can_do(marigold, "drink"), "a resident who is not thirsty is not offered a drink")
	marigold.needs["thirst"] = 60.0
	check(world._can_do(marigold, "drink"), "a thirsty villager may drink")

	# Every water source is reachable from the glade.
	for place: String in WORLD.DRINK_PLACES:
		check(WORLD.LANDMARKS.has(place), "%s is a landmark" % place)
		check(not world.map_grid.get_point_path(world._cell(WORLD.LANDMARKS.home),
			world._cell(WORLD.LANDMARKS[place])).is_empty(), "%s can be walked to" % place)

	# The nearest source wins: Marigold at home drinks from her rain barrel, Alder from the well.
	marigold.spot = WORLD.LANDMARKS[VillagerCast.home("marigold")]
	alder.spot = WORLD.LANDMARKS[VillagerCast.home("alder")]
	check(world._habitat_target(marigold, "drink") == "burrowes_rain_barrel",
		"Marigold drinks at the Burrowes rain barrel (%s)" % world._habitat_target(marigold, "drink"))
	check(world._habitat_target(alder, "drink") == "well", "Alder drinks at the Lanternfold well (%s)"
		% world._habitat_target(alder, "drink"))
	check(not world._route_for_action(marigold, "drink").is_empty(), "there is a route to the water")

	# Drinking at the source lowers thirst; elsewhere nothing happens.
	marigold.spot = WORLD.LANDMARKS.burrowes_rain_barrel
	marigold.trail.clear()
	marigold.intent = "drink"
	world._arrive(marigold)
	check(is_equal_approx(float(marigold.needs.thirst), 0.0 if 60.0 - WORLD.DRINK_RELIEF < 0.0 else 60.0 - WORLD.DRINK_RELIEF),
		"drinking lowers thirst (%.1f)" % float(marigold.needs.thirst))
	check(marigold.last_action_result.contains("rain barrel"), "the result names the water (%s)" % marigold.last_action_result)
	alder.needs["thirst"] = 80.0
	alder.spot = WORLD.LANDMARKS.well + Vector2(-300, 0)
	alder.trail.clear()
	alder.intent = "drink"
	world._arrive(alder)
	check(is_equal_approx(float(alder.needs.thirst), 80.0), "drinking away from water does nothing")

	# Animals drink too; the fish never do.
	for actor: GladeResident in world.cast:
		if actor.id in ["pip", "rowan"]:
			actor.needs["thirst"] = 90.0
			check(world._can_do(actor, "drink"), "%s may drink when thirsty" % actor.id)
		if actor is WORLD.POND_FISH:
			actor.needs["thirst"] = 90.0
			check(not world._can_do(actor, "drink"), "fish do not drink")

	# The ledger offers the matching core goal to a thirsty gnome.
	check(world.goal_ledger.goals.has("core.quench_thirst"), "the ledger has core.quench_thirst")
	world.free()
	print("drink_smoke: %d failed" % failed)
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
