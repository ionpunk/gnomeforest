extends SceneTree

const WORLD := preload("res://scripts/world.gd")

var failed := 0

func _initialize() -> void:
	await process_frame
	var directory := "user://frog-hunt-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var world: GladeWorld = WORLD.new()
	root.add_child(world)
	world.open_world(directory, false)
	var moss: GladeResident = world._conversation_resident("moss")
	var pip: GladeResident = world._conversation_resident("pip")
	# By day the frog can hunt dragonflies; nobody else is offered the hunt.
	world.minute = 12 * 60
	world._refresh_decor()
	check(world._can_do(moss, "snap_prey") and not world._can_do(pip, "snap_prey"),
		"only the frog may hunt, and by day there are dragonflies to take")
	check(world._prey_choice() == "dragonfly", "midday prey is a dragonfly")
	moss.hunger = 80.0
	moss.spot = GladeWorld.LANDMARKS.pond_shore
	moss.intent = "snap_prey"
	moss.trail.clear()
	var stock_before: int = world.prey_stock.dragonfly
	world._arrive(moss)
	check(world.prey_stock.dragonfly == stock_before - 1 and moss.hunger < 80.0,
		"snapping a dragonfly uses up one and eases the frog's hunger")
	check(world.dragonflies.flying_count() == stock_before - 1, "one fewer dragonfly is drawn in flight")
	check(moss.glow_until == 0, "a dragonfly does not make the frog glow")
	# At night the frog eats a firefly and glows for a while.
	world.minute = 23 * 60
	world._refresh_decor()
	check(world._prey_choice() == "firefly", "night prey is a firefly")
	moss.intent = "snap_prey"
	world._arrive(moss)
	check(moss.glow_until == world.minute + GladeWorld.FROG_GLOW_MINUTES and moss.get_node_or_null("FireflyGlow") != null
		and moss.get_node("FireflyGlow").visible, "eating a firefly makes the frog glow")
	moss.glow_until = world.minute + 1
	world.advance()
	world.advance()
	check(moss.glow_until == 0 and not moss.get_node("FireflyGlow").visible, "the glow fades after a while")
	# Without prey the hunt is not offered, and eaten prey returns slowly.
	world.minute = 12 * 60
	world._refresh_decor()
	world.prey_stock.dragonfly = 0
	check(not world._can_do(moss, "snap_prey"), "with no prey about the frog cannot hunt")
	world.prey_regrow_at.dragonfly = world.minute
	world.advance()
	check(world.prey_stock.dragonfly == 1, "a dragonfly returns after the regrow time")
	# Saves keep prey and glow.
	moss.glow_until = world.minute + 50
	world.prey_stock.firefly = 5
	check(world.persist(), "the world saves with prey and glow")
	world.free()
	await process_frame
	var reopened: GladeWorld = WORLD.new()
	root.add_child(reopened)
	reopened.open_world(directory, false)
	check(reopened.prey_stock.firefly == 5 and reopened._conversation_resident("moss").glow_until > 0,
		"prey stock and the frog's glow survive reopening")
	reopened.free()
	await process_frame
	for path: String in DirAccess.get_files_at(directory):
		DirAccess.remove_absolute(directory.path_join(path))
	DirAccess.remove_absolute(directory)
	print("Frog hunt checks: %d failed" % failed)
	quit(1 if failed > 0 else 0)

func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failed += 1
		push_error("FAIL " + label)
