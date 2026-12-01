extends SceneTree

# Fen's fear and Posy's want. Fen at home after dark while Alder is far away grows uneasy; with
# Alder home he settles. Once Posy's winter flower has bloomed, her next talk with Grum is when he
# takes her seriously, recorded once.

const WORLD := preload("res://scripts/world.gd")

var failed := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	await process_frame
	var directory := "user://fen-posy-%d-%d" % [int(Time.get_unix_time_from_system() * 1000.0), randi()]
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var world: GladeWorld = WORLD.new()
	root.add_child(world)
	world.open_world(directory, false)
	var fen := _actor(world, "fen")
	var alder := _actor(world, "alder")
	var posy := _actor(world, "posy")
	var grum := _actor(world, "grum")

	var home: Vector2 = WORLD.LANDMARKS[VillagerCast.home("fen")]
	fen.spot = home
	alder.spot = WORLD.LANDMARKS.post
	world.minute = 12 * 60
	check(not world.left_alone_at_night(fen), "by day nobody is left alone")
	world.minute = 23 * 60
	check(world.left_alone_at_night(fen), "Fen at home at night with Alder at the glade post is left alone")
	# Over twenty minutes both grow uneasy: Fen at home, Alder (a fretting guardian) away.
	for actor: GladeResident in [fen, alder]:
		actor.needs["unease"] = 0.0
		actor.trail.clear()
		actor.intent = "den"
		actor.until = world.minute + 600
	var alder_spot := alder.spot
	for _minute in 20:
		fen.spot = home
		alder.spot = alder_spot
		world.advance()
	check(float(fen.needs.unease) >= 4.0, "Fen grows uneasy (%.1f)" % float(fen.needs.unease))
	check(float(alder.needs.unease) >= 4.0, "Alder frets about him (%.1f)" % float(alder.needs.unease))
	alder.spot = home + Vector2(16, 0)
	check(not world.left_alone_at_night(fen), "with Alder home he is not")

	# Posy and Grum.
	world.minute = 10 * 60
	for actor: GladeResident in [posy, grum]:
		actor.hunger = 10.0
		actor.intent = ""
		actor.until = 0
	posy.spot = WORLD.LANDMARKS.commons
	grum.spot = WORLD.LANDMARKS.commons + Vector2(8, 0)
	world.villager_crafts["winter_flower"] = 3
	posy.trail.clear()
	posy.intent = "talk_grum"
	world._arrive(posy)
	check(not world.wants_met.has("posy.taken_seriously"), "not before the flower blooms")
	world.villager_crafts["winter_flower"] = 6
	posy.trail.clear()
	posy.intent = "talk_grum"
	world._arrive(posy)
	check(world.wants_met.has("posy.taken_seriously"), "after it blooms Grum takes her seriously")
	check(str(world.wants_met_for("posy")).contains("Grum takes her seriously"), "her context says so")
	world.free()
	print("fen_posy_wants_smoke: %d failed" % failed)
	quit(1 if failed > 0 else 0)

func _actor(world: GladeWorld, id: String) -> GladeResident:
	for actor: GladeResident in world.cast:
		if actor.id == id:
			return actor
	return null

func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failed += 1
		push_error("FAIL " + label)
