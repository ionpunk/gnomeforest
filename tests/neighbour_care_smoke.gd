extends SceneTree

# Neighbourly care: Marigold takes a remedy from her shelf to the coldest or dampest villager and it
# warms and dries them; and in a talk, a carried loaf or small kale goes to whichever of the two is
# hungry.

const WORLD := preload("res://scripts/world.gd")

var failed := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	await process_frame
	var directory := "user://neighbour-care-%d-%d" % [int(Time.get_unix_time_from_system() * 1000.0), randi()]
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var world: GladeWorld = WORLD.new()
	root.add_child(world)
	world.open_world(directory, false)
	world.minute = 10 * 60
	var marigold := _actor(world, "marigold")
	var tobias := _actor(world, "tobias")
	var posy := _actor(world, "posy")
	var fen := _actor(world, "fen")
	for actor: GladeResident in world.cast:
		actor.needs["warmth"] = 10.0
		actor.needs["damp"] = 0.0
	for actor: GladeResident in [marigold, tobias, posy, fen]:
		actor.hunger = 10.0
		actor.intent = ""
		actor.until = 0

	# Remedies.
	world.villager_crafts["remedies"] = 2
	check(not world._can_do(marigold, "bring_remedy"), "nobody needs a remedy")
	tobias.needs["warmth"] = 85.0
	check(world._can_do(marigold, "bring_remedy"), "a chilled Tobias needs one")
	check(not world._can_do(posy, "bring_remedy"), "only Marigold brings remedies")
	check(world._remedy_patient_for(marigold) == tobias, "Tobias is the patient")
	check(world.goal_ledger.validate_proposal(world._goal_context(marigold), {"goal": "marigold.tend_the_chilled"}).ok,
		"Marigold's ledger goal to tend him is open")
	check(not world._route_for_action(marigold, "bring_remedy").is_empty(), "there is a route to him")
	marigold.spot = tobias.spot + Vector2(8, 0)
	marigold.trail.clear()
	marigold.intent = "bring_remedy"
	world._arrive(marigold)
	check(float(tobias.needs.warmth) <= 45.0, "the remedy warms him (%.0f)" % float(tobias.needs.warmth))
	check(world.craft_count("dry_remedy") == 1, "one remedy left on the shelf")
	check(str(world.events[0].text).contains("brought Tobias a warming remedy"), "recorded (%s)" % str(world.events[0].text))
	world.villager_crafts["remedies"] = 0
	tobias.needs["warmth"] = 85.0
	check(not world._can_do(marigold, "bring_remedy"), "an empty shelf has nothing to bring")

	# Sharing food in a talk.
	world.try_add_inventory_item(posy.id, "loaf")
	fen.hunger = 70.0
	posy.spot = WORLD.LANDMARKS.commons
	fen.spot = WORLD.LANDMARKS.commons + Vector2(8, 0)
	posy.trail.clear()
	posy.intent = "talk_fen"
	world._arrive(posy)
	check(world.inventory_count(posy.id, "loaf") == 0, "Posy gave her loaf away")
	check(fen.hunger < 70.0, "Fen ate it (hunger %.0f)" % fen.hunger)
	var shared := false
	for event: Dictionary in world.events.slice(0, 3):
		shared = shared or str(event.text).contains("shared a loaf with Fen")
	check(shared, "the sharing is recorded")
	world.free()
	print("neighbour_care_smoke: %d failed" % failed)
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
