extends SceneTree

const WORLD := preload("res://scripts/world.gd")

var failed := 0
var checks := 0

func _initialize() -> void:
	await process_frame
	var directory := "user://resident-bonds-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var world: GladeWorld = WORLD.new()
	root.add_child(world)
	world.open_world(directory, false)
	var himp: GladeResident = world.cast[0]
	var pip: GladeResident = world.cast[1]
	var bramble: GladeResident = world.cast[2]
	var moss: GladeResident = world.cast[3]

	for actor in world.cast:
		actor.spot = GladeWorld.LANDMARKS.home
		actor.intent = "forage"
	world._check_social()
	check(himp.relationships.is_empty() and pip.relationships.is_empty(),
		"ordinary proximity or non-social intent creates no relationship")

	himp.spot = GladeWorld.LANDMARKS.stump
	pip.spot = GladeWorld.LANDMARKS.stump
	bramble.spot = GladeWorld.LANDMARKS.home
	moss.spot = GladeWorld.LANDMARKS.home
	himp.intent = "social"
	pip.intent = "social"
	world.minute += 60
	for actor in [himp, pip]:
		actor.until = world.minute + 36
	world._check_social()
	check(world._bond_score(himp, pip) == 1 and world._bond_score(pip, himp) == 1,
		"a witnessed stump meeting raises both residents' bond scores")
	check(himp.last_companion_id == pip.id and pip.last_companion_id == himp.id,
		"a two-resident meeting records reciprocal companion memories")
	for _meeting in range(GladeWorld.MAX_BOND_SCORE + 2):
		world.minute += 46
		for actor in [himp, pip]:
			actor.until = world.minute + 36
		world._check_social()
	check(world._bond_score(himp, pip) == GladeWorld.MAX_BOND_SCORE
		and world._bond_score(pip, himp) == GladeWorld.MAX_BOND_SCORE,
		"repeated meetings stop at the shared bond-score cap")

	himp.relationships[pip.id] = 3
	pip.relationships[himp.id] = 3
	himp.relationships[bramble.id] = 1
	bramble.relationships[himp.id] = 1
	var eligible: Array[GladeResident] = [bramble, pip, himp]
	check(world._preferred_companion(himp, eligible) == pip,
		"social preference chooses the eligible resident with the stronger bond")
	himp.relationships[bramble.id] = 3
	bramble.relationships[himp.id] = 3
	check(world._preferred_companion(himp, eligible) == bramble,
		"equal bonds resolve deterministically by resident id")
	check(world._preferred_companion(himp, [himp]) == null,
		"a resident is never selected as their own companion")

	world.has_pocket_berry = true
	bramble.hunger = 70.0
	var bramble_before := world._bond_score(himp, bramble)
	world._share_pocket_berry([himp, bramble])
	check(not world.has_pocket_berry and bramble.hunger < 70.0,
		"a successful stump gift consumes the stored berry and feeds its recipient")
	check(world._bond_score(himp, bramble) == mini(GladeWorld.MAX_BOND_SCORE, bramble_before + 1)
		and world._bond_score(bramble, himp) == world._bond_score(himp, bramble),
		"a successful gift raises the same bounded bond in both directions")
	var gift_score := world._bond_score(himp, bramble)
	world._share_pocket_berry([himp, bramble])
	check(world._bond_score(himp, bramble) == gift_score,
		"an unavailable berry cannot raise a bond")

	himp.preferred_companion_id = pip.id
	check(world.persist(), "relationship state saves with the world")
	var saved: Dictionary = world.journal.read("world")
	check(saved.actors.himp.relationships.pip == himp.relationships[pip.id],
		"the save stores a resident's relationship map")
	check(saved.actors.himp.preferred_companion_id == pip.id,
		"the save stores a pending social preference")
	var reopened: GladeWorld = WORLD.new()
	root.add_child(reopened)
	reopened.open_world(directory, false)
	check(reopened._bond_score(reopened.cast[0], reopened.cast[1]) == world._bond_score(himp, pip)
		and reopened._bond_score(reopened.cast[1], reopened.cast[0]) == world._bond_score(himp, pip),
		"reciprocal bonds survive saving and reopening")
	check(reopened.cast[0].last_companion_id == pip.id,
		"legacy companion memory remains available after relationship loading")
	check(reopened.cast[0].preferred_companion_id == pip.id,
		"the pending social preference survives save and reopen")

	var reopened_himp: GladeResident = reopened.cast[0]
	var reopened_pip: GladeResident = reopened.cast[1]
	var reopened_bramble: GladeResident = reopened.cast[2]
	for actor in reopened.cast:
		actor.relationships.clear()
		actor.spot = GladeWorld.LANDMARKS.home
		actor.intent = "forage"
		actor.trail.clear()
	reopened.last_social = -120
	reopened_himp.spot = GladeWorld.LANDMARKS.stump
	reopened_himp.intent = "social"
	reopened_himp.preferred_companion_id = reopened_pip.id
	reopened_bramble.spot = GladeWorld.LANDMARKS.stump
	reopened_bramble.intent = "social"
	reopened.minute += 60
	for actor in [reopened_himp, reopened_bramble]:
		actor.until = reopened.minute + 36
	reopened._check_social()
	check(reopened_himp.last_companion_id == reopened_bramble.id
		and reopened._bond_score(reopened_himp, reopened_bramble) == 1,
		"a preferred peer who is absent cannot override the actual co-present companion")
	for actor in reopened.cast:
		actor.relationships.clear()
	reopened.last_social = -120
	reopened.minute += 60
	reopened_pip.spot = GladeWorld.LANDMARKS.stump
	reopened_pip.intent = "social"
	reopened_himp.last_companion_id = ""
	reopened_himp.preferred_companion_id = reopened_pip.id
	for actor in [reopened_himp, reopened_pip, reopened_bramble]:
		actor.until = reopened.minute + 36
	reopened._check_social()
	check(reopened_himp.last_companion_id == reopened_pip.id,
		"an accepted preference breaks an equal-bond tie among residents at the stump")
	check(reopened._bond_score(reopened_himp, reopened_pip) == 1
		and reopened._bond_score(reopened_pip, reopened_himp) == 1,
		"a real preferred meeting raises the reciprocal bond exactly once")
	reopened._check_social()
	check(reopened._bond_score(reopened_himp, reopened_pip) == 1,
		"rechecking the same meeting cannot raise its bond twice")

	var legacy: Dictionary = reopened.journal.read("world")
	for actor_id: String in legacy.actors:
		legacy.actors[actor_id].erase("relationships")
	check(reopened.journal.write("world", legacy), "the test writes a pre-relationship save")
	var migrated: GladeWorld = WORLD.new()
	root.add_child(migrated)
	migrated.open_world(directory, false)
	check(migrated.cast[0].relationships.is_empty() and migrated.cast[1].relationships.is_empty(),
		"older saves without relationship maps load with neutral bonds")
	check(migrated.cast[0].last_companion_id == pip.id,
		"older saves keep their existing companion memory")

	print("Resident bond checks: %d passed, %d failed" % [checks - failed, failed])
	quit(1 if failed > 0 else 0)

func check(condition: bool, label: String) -> void:
	checks += 1
	if condition:
		print("PASS ", label)
	else:
		failed += 1
		push_error("FAIL " + label)
