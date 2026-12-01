extends SceneTree

# Personal villager crafts: Wren's quilt, Alder's story, Pebble's warm stones. Only the owner may
# take the action, finishing it at the right place adds to a saved count, the quilt ends at 11
# squares, and the count reaches the model and the chooser as context.

const WORLD := preload("res://scripts/world.gd")

var failed := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	await process_frame
	var directory := "user://villager-crafts-%d-%d" % [int(Time.get_unix_time_from_system() * 1000.0), randi()]
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var world: GladeWorld = WORLD.new()
	root.add_child(world)
	world.open_world(directory, false)
	var wren := _actor(world, "wren")
	var alder := _actor(world, "alder")
	var pebble := _actor(world, "pebble")
	for actor: GladeResident in [wren, alder, pebble]:
		actor.hunger = 10.0
	check(world._can_do(wren, "stitch_quilt") and not world._can_do(alder, "stitch_quilt")
		and not world._can_do(pebble, "stitch_quilt"), "only Wren may stitch the quilt")
	check(world._can_do(alder, "write_story") and world._can_do(pebble, "find_stone")
		and not world._can_do(wren, "find_stone"), "Alder writes and Pebble looks for stones, each alone")
	wren.hunger = 80.0
	check(not world._can_do(wren, "stitch_quilt"), "a very hungry villager does not settle to a craft")
	wren.hunger = 10.0
	check(world._habitat_target(wren, "stitch_quilt") == "" and WORLD.ACTIONS.stitch_quilt[0] == "dye_yard",
		"Wren stitches at the quilt frame in the dye yard")
	check(world._habitat_target(alder, "write_story") == VillagerCast.home(alder.id),
		"Alder writes at his own home")

	# Arriving at the quilt frame finishes a square.
	wren.spot = WORLD.LANDMARKS.dye_yard
	wren.trail.clear()
	wren.intent = "stitch_quilt"
	world._arrive(wren)
	check(world.craft_count("stitch_quilt") == 1 and str(world.events[0].text).contains("square 1"),
		"finishing at the quilt frame stitches the first square (%s)" % str(world.events[0].text))
	# Away from the place nothing is made.
	alder.spot = WORLD.LANDMARKS[VillagerCast.home(alder.id)] + Vector2(400, 0)
	alder.trail.clear()
	alder.intent = "write_story"
	world._arrive(alder)
	check(world.craft_count("write_story") == 0, "a craft finished away from its place makes nothing")

	var entry: Dictionary = world.perception(false, false, {"wren": true})[0]
	check(str(entry.get("craft", {}).get("progress", "")) == "1 of 11 squares stitched",
		"the quilt's progress is in Wren's context (%s)" % str(entry.get("craft", {})))
	check(GladeChooser.state_paragraph(entry).contains("Own craft: Quilt of the Year, 1 of 11"),
		"the chooser reads the craft too")
	check(bool(world._goal_context(wren).facts.get("craft.unfinished", false)), "the ledger sees an unfinished quilt")

	world.villager_crafts["quilt_squares"] = 11
	check(not world._can_do(wren, "stitch_quilt") and not bool(world._goal_context(wren).facts["craft.unfinished"]),
		"a finished quilt is offered no more")
	world.villager_crafts["warm_stones"] = 4
	check(world.persist(), "the world saves with the crafts")
	var reopened: GladeWorld = WORLD.new()
	root.add_child(reopened)
	reopened.open_world(directory, false)
	check(reopened.craft_count("stitch_quilt") == 11 and reopened.craft_count("find_stone") == 4,
		"craft counts come back after reopening")
	reopened.free()
	world.free()
	print("Villager crafts smoke: %d failed" % failed)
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
