extends SceneTree

# Talking with a named villager (Kevin 2026-11-30: one option per person). Offered for known, awake
# villagers (closest few); validated by the world; on meeting both feel less lonely and the bond grows;
# Hazel counts whose true story she has heard, saved with the world.

const WORLD := preload("res://scripts/world.gd")

var failed := 0

func _initialize() -> void:
	await process_frame
	var directory := "user://talk-action-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var world: GladeWorld = WORLD.new()
	root.add_child(world)
	world.open_world(directory, false)
	world.minute = 11 * 60
	var hazel: GladeResident = world._conversation_resident("hazel")
	var tobias: GladeResident = world._conversation_resident("tobias")
	var grum: GladeResident = world._conversation_resident("grum")
	for actor in world.cast:
		actor.intent = ""
		actor.until = 0
		actor.trail.clear()
		actor.hunger = 10.0
	check(world._can_do(hazel, "talk_tobias") and not world._can_do(hazel, "talk_hazel"),
		"Hazel may talk with her old friend Tobias but not with herself")
	hazel.relationships.erase("grum")
	grum.relationships.erase("hazel")
	check(not world._can_do(hazel, "talk_grum"), "a villager she does not know yet is not offered")
	check(not world._can_do(world._conversation_resident("pip"), "talk_tobias"), "animals have no talk options")
	var offers: Array[String] = world._talk_offers(hazel)
	check(offers.size() > 0 and offers.size() <= WORLD.TALK_OFFER_LIMIT, "at most %d people are offered (%s)" % [WORLD.TALK_OFFER_LIMIT, str(offers)])
	var context: Dictionary = {}
	for entry: Dictionary in world.perception(false):
		if entry.id == "hazel":
			context = entry
	var offered_talks := 0
	for action: Variant in context.offered_actions:
		if str(action).begins_with(WORLD.TALK_PREFIX):
			offered_talks += 1
	check(offered_talks == offers.size() and context.has("true_stories")
		and int(context.true_stories.of) == 9, "the perception offers those talks and Hazel's story count")
	var options := world.chooser_options(hazel, context)
	var labelled := false
	for option: Dictionary in options:
		if str(option.id) == offers[0]:
			labelled = str(option.label).begins_with("Talking with ")
	check(labelled, "the chooser sees a named option per person")
	tobias.spot = Vector2(560, 300)
	tobias.position = tobias.spot
	hazel.spot = tobias.spot + Vector2(16, 0)
	hazel.position = hazel.spot
	var bond_before := world._bond_score(hazel, tobias)
	hazel.needs["social"] = 80.0
	tobias.needs["social"] = 80.0
	hazel.intent = "talk_tobias"
	world._arrive(hazel)
	check(world._bond_score(hazel, tobias) == mini(bond_before + 1, WORLD.MAX_BOND_SCORE)
		and float(hazel.needs.social) < 80.0 and float(tobias.needs.social) < 80.0,
		"meeting eases both villagers' loneliness and grows the bond")
	check((world.talked_with.get("hazel", []) as Array) == ["tobias"]
		and str(world.events[0].text).begins_with("Hazel heard Tobias's story"), "Hazel counts Tobias's true story")
	tobias.spot = Vector2(900, 300)
	hazel.intent = "talk_tobias"
	world._arrive(hazel)
	check(hazel.last_action_result.contains("moved on"), "a villager who has walked off is not talked with")
	check(world.persist(), "save")
	world.free()
	var reopened: GladeWorld = WORLD.new()
	root.add_child(reopened)
	reopened.open_world(directory, false)
	check((reopened.talked_with.get("hazel", []) as Array) == ["tobias"], "the stories heard survive a reopen")
	reopened.free()
	print("Talk action smoke: %d failed" % failed)
	quit(1 if failed > 0 else 0)

func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failed += 1
		push_error("FAIL " + label)
