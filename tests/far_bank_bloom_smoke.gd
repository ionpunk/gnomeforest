extends SceneTree

# Tobias's want to see the far bank in full flood bloom: in spring, within two days of a drizzle, he
# may watch it from the lookout by day, once a day; the first time is recorded as his want met.

const WORLD := preload("res://scripts/world.gd")

var failed := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	await process_frame
	var directory := "user://far-bank-bloom-%d-%d" % [int(Time.get_unix_time_from_system() * 1000.0), randi()]
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var world: GladeWorld = WORLD.new()
	root.add_child(world)
	world.open_world(directory, false)
	var tobias := _actor(world, "tobias")
	var hazel := _actor(world, "hazel")
	for actor: GladeResident in [tobias, hazel]:
		actor.hunger = 10.0
		actor.intent = ""
		actor.until = 0

	world.minute = 2 * 1440 + 10 * 60  # spring day 3: clear, clear, mist
	check(not world.far_bank_in_bloom(), "no bloom without recent rain")
	check(not world._can_do(tobias, "watch_bloom"), "nothing to watch")
	world.minute = 4 * 1440 + 10 * 60  # a drizzle day in spring
	check(world.far_bank_in_bloom(), "spring rain floods the far bank into bloom")
	check(world._can_do(tobias, "watch_bloom"), "Tobias may go and watch it")
	check(not world._can_do(hazel, "watch_bloom"), "it is Tobias's want")
	world.minute = 32 * 1440 + 10 * 60  # summer
	check(not world.far_bank_in_bloom(), "only in spring")
	world.minute = 4 * 1440 + 10 * 60

	tobias.spot = WORLD.LANDMARKS.lookout
	tobias.trail.clear()
	tobias.intent = "watch_bloom"
	world._arrive(tobias)
	check(world.bloom_seen and str(world.events[0].text).contains("full flood bloom"), "his want is met (%s)" % str(world.events[0].text))
	check(not world._can_do(tobias, "watch_bloom"), "once a day")
	world.persist()
	world.free()
	var reopened: GladeWorld = WORLD.new()
	root.add_child(reopened)
	reopened.open_world(directory, false)
	check(reopened.bloom_seen, "it stays met after a save")
	reopened.free()
	print("far_bank_bloom_smoke: %d failed" % failed)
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
