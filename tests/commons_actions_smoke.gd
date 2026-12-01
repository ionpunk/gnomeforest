extends SceneTree

# Root-fall commons actions (Kevin 2026-11-30): gnomes can sit together on a bench (lonely less, bond
# grows, companion pick applies), light the jar-lanterns at dusk (dark unless someone does, once a
# night) and sweep the terrace (daytime, once a day). Animals get none of them. Saved and reloaded.

const WORLD := preload("res://scripts/world.gd")

var failed := 0

func _initialize() -> void:
	await process_frame
	var directory := "user://commons-actions-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var world: GladeWorld = WORLD.new()
	root.add_child(world)
	world.open_world(directory, false)
	var wren := _resident(world, "wren")
	var alder := _resident(world, "alder")
	var wolfy := _resident(world, "wolfy")
	check(wren != null and alder != null and wolfy != null, "the test residents exist")
	check(WORLD.LANDMARKS.has("commons") and world.terrain.commons_props != null, "the commons is a landmark")
	world.minute = 10 * 60
	for actor: GladeResident in [wren, alder]:
		actor.hunger = 10.0
	check(world._can_do(wren, "tidy_terrace"), "a gnome may sweep the terrace by day")
	check(world._can_do(wren, "commons_bench"), "a gnome may sit at the commons")
	check(not world._can_do(wren, "light_lanterns"), "nobody lights lanterns at mid-morning")
	check(not world._can_do(wolfy, "commons_bench") and not world._can_do(wolfy, "tidy_terrace"), "animals do not use the commons")
	_put_at_commons(wren)
	world._choose(wren, "tidy_terrace")
	check(world.last_terrace_tidy_day == int(world.minute / WORLD.DAY), "Wren swept the terrace")
	check(not world._can_do(alder, "tidy_terrace"), "once a day is enough")
	# Sitting together.
	world.minute = 11 * 60
	_put_at_commons(wren)
	_put_at_commons(alder)
	var bond_before: int = world._bond_score(wren, alder)
	var social_before := float(alder.needs["social"])
	world._choose(wren, "commons_bench")
	world._choose(alder, "commons_bench")
	check(world.apply_companion_choice("alder", "wren") or world._bond_score(alder, wren) <= 0,
		"the companion pick applies to a bench visit")
	world._check_commons_gathering()
	check(world.last_commons_gathering == world.minute, "the two sat together")
	check(world._bond_score(wren, alder) > bond_before, "they know each other better")
	check(float(alder.needs["social"]) < social_before or social_before == 0.0, "Alder feels less lonely")
	# Lanterns: dusk, lit by a resident, once a night.
	world.minute = 20 * 60 + 30
	wren.until = 0
	wren.intent = ""
	check(world._can_do(wren, "light_lanterns"), "at dusk a gnome may light the lanterns")
	world._refresh_decor()
	check(not world.terrain.commons_props.lanterns_lit(), "they are dark until someone does")
	_put_at_commons(wren)
	world._choose(wren, "light_lanterns")
	check(world.commons_lanterns_lit() and world.terrain.commons_props.lanterns_lit(), "Wren lit the jar-lanterns")
	check(not world._can_do(alder, "light_lanterns"), "they need lighting only once a night")
	world.minute = WORLD.DAY + 3 * 60
	check(world.commons_lanterns_lit(), "still lit in the small hours")
	world.minute = WORLD.DAY + 21 * 60
	check(not world.commons_lanterns_lit(), "the next night they need lighting again")
	# Saved and reloaded.
	world.minute = 20 * 60 + 40
	world.persist()
	var reloaded: GladeWorld = WORLD.new()
	root.add_child(reloaded)
	reloaded.open_world(directory, false)
	check(reloaded.commons_lanterns_night == world.commons_lanterns_night and reloaded.last_terrace_tidy_day == world.last_terrace_tidy_day,
		"the commons state is saved")
	reloaded.free()
	world.free()
	print("Commons actions smoke: %d failed" % failed)
	quit(1 if failed > 0 else 0)

func _resident(world: GladeWorld, id: String) -> GladeResident:
	for actor in world.cast:
		if actor.id == id:
			return actor
	return null

func _put_at_commons(actor: GladeResident) -> void:
	actor.spot = WORLD.LANDMARKS.commons
	actor.position = actor.spot
	actor.trail.clear()
	actor.until = 0

func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failed += 1
		push_error("FAIL " + label)
