extends SceneTree

# Bread: Marigold or Posy bakes three loaves at the Burrowes bakehouse once a day, a villager carrying
# loaves leaves them at the root-fall commons, and anyone hungry eats one there. Loaves left at the
# commons go stale after two days.

const WORLD := preload("res://scripts/world.gd")

var failed := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	await process_frame
	var directory := "user://bread-%d-%d" % [int(Time.get_unix_time_from_system() * 1000.0), randi()]
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var world: GladeWorld = WORLD.new()
	root.add_child(world)
	world.open_world(directory, false)
	world.minute = 9 * 60
	var marigold := _actor(world, "marigold")
	var fen := _actor(world, "fen")
	for actor: GladeResident in [marigold, fen]:
		actor.hunger = 10.0
		actor.intent = ""
		actor.until = 0

	check(world._can_do(marigold, "bake_bread"), "Marigold may bake")
	check(not world._can_do(fen, "bake_bread"), "Fen does not bake")
	check(not world._can_do(fen, "eat_commons_bread"), "no bread at the commons yet")

	check(world.goal_ledger.validate_proposal(world._goal_context(marigold), {"goal": "marigold.bread_for_the_commons"}).ok,
		"the bread goal is open for Marigold")
	marigold.spot = WORLD.LANDMARKS.bakehouse
	marigold.trail.clear()
	marigold.intent = "bake_bread"
	world._arrive(marigold)
	check(world.inventory_count("marigold", "loaf") == WORLD.LOAVES_PER_BAKE, "three loaves in her pack")
	check(str(world.events[0].text).contains("baked 3 loaves"), "the baking is recorded (%s)" % str(world.events[0].text))
	check(not world._can_do(marigold, "bake_bread"), "the oven is fired once a day")
	check(not world.goal_ledger.validate_proposal(world._goal_context(posy_or(world)), {"goal": "posy.bread_for_the_commons"}).ok,
		"once the oven is used Posy's bread goal is closed")

	check(world._can_do(marigold, "share_bread"), "she may take the loaves to the commons")
	marigold.spot = WORLD.LANDMARKS.commons
	marigold.trail.clear()
	marigold.intent = "share_bread"
	world._arrive(marigold)
	check(world.commons_bread_count() == 3 and world.inventory_count("marigold", "loaf") == 0,
		"the loaves are at the commons (%d)" % world.commons_bread_count())
	world._refresh_decor()
	var shown := 0
	for loaf: Sprite2D in world.terrain.commons_props.loaves:
		shown += 1 if loaf.visible else 0
	var has_art := UniqueArt.item_texture("loaf") != null
	check(shown == (3 if has_art else 0), "the loaves show on the terrace when the loaf has art (%d shown)" % shown)

	fen.hunger = 60.0
	check(world._can_do(fen, "eat_commons_bread"), "hungry Fen may eat one")
	fen.spot = WORLD.LANDMARKS.commons
	fen.trail.clear()
	fen.intent = "eat_commons_bread"
	world._arrive(fen)
	check(fen.hunger < 60.0 and world.commons_bread_count() == 2, "Fen ate a loaf (hunger %.0f)" % fen.hunger)

	world.persist()
	world.free()
	var reopened: GladeWorld = WORLD.new()
	root.add_child(reopened)
	reopened.open_world(directory, false)
	reopened.minute = 10 * 60
	check(reopened.commons_bread_count() == 2, "the commons bread survives a save")
	reopened.minute = 4 * 1440 + 10 * 60
	check(reopened.commons_bread_count() == 0, "old loaves go stale")
	reopened.free()
	print("bread_smoke: %d failed" % failed)
	quit(1 if failed > 0 else 0)

func posy_or(world: GladeWorld) -> GladeResident:
	return _actor(world, "posy")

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
