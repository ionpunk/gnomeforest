extends SceneTree

# Hand lanterns (Kevin 2026-11-30): Tobias makes them at home and keeps one; talking with a villager
# who has none hands over a spare. A carried lantern glows after dusk, keeps unease from rising away
# from home at night, and opens a lantern-lit night walk.

const WORLD := preload("res://scripts/world.gd")

var failed := 0

func _initialize() -> void:
	await process_frame
	var directory := "user://hand-lantern-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var world: GladeWorld = WORLD.new()
	root.add_child(world)
	world.open_world(directory, false)
	var tobias := _resident(world, "tobias")
	var wren := _resident(world, "wren")
	check(tobias != null and wren != null, "Tobias and Wren exist")
	world.minute = 10 * 60
	tobias.hunger = 10.0
	wren.hunger = 10.0
	check(world._can_do(tobias, "make_hand_lantern"), "Tobias may make a hand lantern")
	check(not world._can_do(wren, "make_hand_lantern"), "only Tobias makes them")
	_put_at(tobias, WORLD.LANDMARKS[VillagerCast.home("tobias")])
	world._choose(tobias, "make_hand_lantern")
	check(world.inventory_count("tobias", WORLD.HAND_LANTERN) == 1, "he made one and keeps it")
	_put_at(tobias, WORLD.LANDMARKS[VillagerCast.home("tobias")])
	world._choose(tobias, "make_hand_lantern")
	check(world.inventory_count("tobias", WORLD.HAND_LANTERN) == 2, "and a spare")
	check(not world._can_do(tobias, "make_hand_lantern"), "two is all he can carry")
	# Talking hands the spare to a villager without one.
	_put_at(tobias, wren.spot)
	tobias.position = wren.position
	world._arrive_talk(tobias, "talk_wren")
	check(world.inventory_count("wren", WORLD.HAND_LANTERN) == 1 and world.inventory_count("tobias", WORLD.HAND_LANTERN) == 1,
		"Tobias gave Wren his spare")
	world._arrive_talk(tobias, "talk_wren")
	check(world.inventory_count("wren", WORLD.HAND_LANTERN) == 1, "no second lantern for someone who has one")
	# By day it is dark; after dusk it glows.
	world.minute = 12 * 60
	check(not world.lantern_lit_for(wren) and not world._can_do(wren, "night_walk"), "no lantern light or night walk at noon")
	world.minute = 21 * 60
	wren.intent = ""
	wren.until = 0
	check(world.lantern_lit_for(wren), "Wren's lantern is lit after dusk")
	check(world._can_do(wren, "night_walk"), "a lantern-lit night walk is offered")
	var marigold := _resident(world, "marigold")
	marigold.intent = ""
	marigold.until = 0
	check(not world._can_do(marigold, "night_walk"), "not to someone without a lantern")
	world.advance()
	check(wren.lantern_light_on(), "the lantern's light shows on the map")
	check(wren.is_carrying_lantern() and wren.carried_lantern.texture.get_size() == Vector2(16, 16),
		"Wren carries the 16 x 16 lantern at her side")
	check(not marigold.is_carrying_lantern(), "Marigold, without one, carries nothing")
	check(UniqueArt.candidates(UniqueArt.item_pool("hand_lantern")).size() >= 2,
		"the lantern keeps spare looks to switch to by hand")
	wren.facing = "left"
	wren._sync_carried_lantern()
	var left_x := wren.carried_lantern.position.x
	wren.facing = "right"
	wren._sync_carried_lantern()
	check(left_x < 0.0 and wren.carried_lantern.position.x > 0.0, "it hangs on the side she faces")
	wren.facing = "up"
	wren._sync_carried_lantern()
	check(wren.carried_lantern.show_behind_parent, "and behind her when she walks away")
	# Unease away from home at night: rises without a lantern, not with one.
	var needs_with := {"unease": 20.0}
	var needs_without := {"unease": 20.0}
	NeedsTraits.advance_felt(needs_with, 2000.0, 23 * 60, false, true, false, true)
	NeedsTraits.advance_felt(needs_without, 2000.0, 23 * 60, false, true, false, false)
	check(float(needs_without.unease) > 20.0 and float(needs_with.unease) < float(needs_without.unease),
		"a lantern keeps night unease from rising away from home")
	# The walk itself.
	_put_at(wren, WORLD.LANDMARKS.fern)
	wren.needs["boredom"] = 60.0
	world._choose(wren, "night_walk")
	check(float(wren.needs.boredom) < 60.0, "the night walk eases boredom")
	world.free()
	print("Hand lantern smoke: %d failed" % failed)
	quit(1 if failed > 0 else 0)

func _resident(world: GladeWorld, id: String) -> GladeResident:
	for actor in world.cast:
		if actor.id == id:
			return actor
	return null

func _put_at(actor: GladeResident, spot: Vector2) -> void:
	actor.spot = spot
	actor.position = spot
	actor.trail.clear()
	actor.until = 0
	actor.intent = ""

func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failed += 1
		push_error("FAIL " + label)
