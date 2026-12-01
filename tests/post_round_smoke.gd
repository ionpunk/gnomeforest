extends SceneTree

# Alder's post round: a note left at the letter post for another villager can be read there as
# before, or Alder collects it and carries it to the addressee's door, where they read it at home.

const WORLD := preload("res://scripts/world.gd")

var failed := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	await process_frame
	var directory := "user://post-round-%d-%d" % [int(Time.get_unix_time_from_system() * 1000.0), randi()]
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var world: GladeWorld = WORLD.new()
	root.add_child(world)
	world.open_world(directory, false)
	var alder := _actor(world, "alder")
	var wren := _actor(world, "wren")
	var hazel := _actor(world, "hazel")
	for actor: GladeResident in [alder, wren, hazel]:
		actor.hunger = 10.0

	world.notes = []
	check(not world._can_do(alder, "collect_post"), "no letters, no round")
	world.notes = [
		{"text": "For Wren.", "minute": 0, "read": false, "to": "wren"},
		{"text": "For Hazel.", "minute": 0, "read": false, "to": "hazel"},
		{"text": "For Alder himself.", "minute": 0, "read": false, "to": "alder"},
	]
	check(world._can_do(alder, "collect_post"), "Alder may collect letters for others")
	check(not world._can_do(wren, "collect_post"), "only Alder keeps the post")
	check(world._can_do(wren, "read") and world._habitat_target(wren, "read") == "post",
		"before the round Wren can read her note at the letter post")

	# Collecting takes the two letters for others, not his own.
	alder.spot = WORLD.LANDMARKS.post
	alder.trail.clear()
	alder.intent = "collect_post"
	world._arrive(alder)
	check(world._post_bag("alder").size() == 2, "two letters in the bag (%d)" % world._post_bag("alder").size())
	check(str(world.events[0].text).contains("2 letters"), "the collection is recorded (%s)" % str(world.events[0].text))
	check(not world._can_do(wren, "read"), "a letter in the bag cannot be read yet")
	check(world._can_do(alder, "read") and world._habitat_target(alder, "read") == "post",
		"Alder's own note stays at the post")
	var context: Dictionary = world.perception(false, false, {"alder": true})[0]
	check(context.has("post_round") and int(context.post_round.in_bag) == 2, "Alder's context carries the round")

	# Delivering goes to the nearest addressee's door.
	check(world._can_do(alder, "deliver_post"), "Alder may deliver")
	alder.spot = WORLD.LANDMARKS[VillagerCast.home("wren")] + Vector2(32, 0)
	var door := world._habitat_target(alder, "deliver_post")
	check(door == VillagerCast.home("wren"), "the nearest door is Wren's (%s)" % door)
	check(not world._route_for_action(alder, "deliver_post").is_empty(), "there is a route to the door")
	alder.spot = WORLD.LANDMARKS[door]
	alder.trail.clear()
	alder.intent = "deliver_post"
	world._arrive(alder)
	check(bool(world.notes[0].get("delivered", false)) and not bool(world.notes[0].get("carried", false)),
		"Wren's letter is at her door")
	check(world._post_bag("alder").size() == 1, "one letter left in the bag")
	check(str(world.events[0].text).contains("Wren's door"), "the delivery is recorded (%s)" % str(world.events[0].text))

	# Wren reads it at home, not at the post.
	check(world._can_do(wren, "read") and world._habitat_target(wren, "read") == VillagerCast.home("wren"),
		"Wren reads the delivered letter at home")
	wren.spot = WORLD.LANDMARKS.post
	wren.trail.clear()
	wren.intent = "read"
	world._arrive(wren)
	check(not world.notes[0].read, "the letter is not read at the post")
	wren.spot = WORLD.LANDMARKS[VillagerCast.home("wren")]
	wren.trail.clear()
	wren.intent = "read"
	world._arrive(wren)
	check(world.notes[0].read and str(world.events[0].text).contains("at home"), "read at home (%s)" % str(world.events[0].text))

	# The round state survives a save.
	world.persist()
	world.free()
	var reopened: GladeWorld = WORLD.new()
	root.add_child(reopened)
	reopened.open_world(directory, false)
	check(reopened._post_bag("alder").size() == 1, "the bag survives reopening")
	reopened.free()
	print("post_round_smoke: %d failed" % failed)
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
