extends SceneTree

const SIGHTINGS := preload("res://scripts/region_sightings.gd")
const CAMERA := preload("res://scripts/glade_camera.gd")
const WORLD := preload("res://scripts/world.gd")
const JOURNAL := preload("res://scripts/journal.gd")

var passed := 0
var failed := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	_check_sighting_ledger()
	await _check_camera_and_world()
	print("Region sighting smoke: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)

func _check_sighting_ledger() -> void:
	var system := SIGHTINGS.new()
	var sightings: Dictionary = {}
	_check(system.record("Glade", 2, Vector2(208, 152), sightings), "first camera sighting records")
	_check(not system.record("Glade", 3, Vector2(220, 160), sightings), "revisiting a region does not replace its first sighting")
	_check(system.record("Birch Grove", 4, Vector2(560, 100), sightings), "another named region has an independent first sighting")
	_check(sightings["Glade"].day == 2 and sightings["Glade"].region == "Glade"
		and is_equal_approx(sightings["Glade"].x, 208.0) and is_equal_approx(sightings["Glade"].y, 152.0),
		"first record preserves region, glade day, and point")
	var restored := system.restore_state(sightings)
	_check(not system.record("Glade", 9, Vector2(300, 180), restored), "reopen state deduplicates the previously seen region")
	_check(system.restore_state({}).is_empty(), "legacy saves default to no sightings")
	_check(system.restore_state({"Glade": {"region": "Wrong", "day": 2, "x": 8, "y": 9}}).is_empty(),
		"invalid mismatched saved region is ignored")

func _check_camera_and_world() -> void:
	var camera := CAMERA.new()
	root.add_child(camera)
	await process_frame
	var emitted: Array[Vector2] = []
	camera.visitor_center_changed.connect(func(point: Vector2) -> void: emitted.append(point))
	camera.focus_on(Vector2(10000, 10000))
	_check(emitted.size() == 1 and emitted[0].is_equal_approx(camera._clamped_position(
		Vector2(10000, 10000), camera.zoom.x)), "explicit focus emits the final clamped camera center")
	var before_automatic := emitted.size()
	camera.start_observing()
	await process_frame
	camera.stop_observing()
	_check(emitted.size() == before_automatic, "observation drift does not create camera sightings")
	var world := WORLD.new()
	root.add_child(world)
	var directory := "user://region-sightings-%d" % Time.get_ticks_usec()
	_check(DirAccess.make_dir_absolute(directory) == OK, "create isolated region sighting save")
	world.open_world(directory, false)
	var before_follow := emitted.size()
	camera.follow_resident(world.cast[0])
	world.cast[0].position += Vector2(80, 40)
	await process_frame
	_check(emitted.size() == before_follow, "resident-follow movement does not create camera sightings")
	camera.stop_following()
	world.minute = 5 * WORLD.DAY + 88
	var point := Vector2(208, 152)
	_check(world.record_camera_center_sighting(point), "world records a named region at the current glade day")
	_check(not world.record_camera_center_sighting(point), "world suppresses duplicate region sightings")
	_check(world.persist(), "persist first region camera sighting")
	var saved: Dictionary = world.journal.read("world")
	_check(saved.get("region_sightings", {}).get("Glade", {}).get("day", -1) == 5,
		"save stores the camera sighting day and named region")
	var reopened := WORLD.new()
	root.add_child(reopened)
	reopened.open_world(directory, false)
	_check(reopened.region_sightings.get("Glade", {}).get("x", -1) == 208.0
		and reopened.region_sightings.get("Glade", {}).get("y", -1) == 152.0,
		"reopen restores the original first camera point")
	_check(not reopened.record_camera_center_sighting(point), "reopen does not grant a duplicate first sighting")
	var journal := JOURNAL.new()
	journal.directory = directory
	_check(journal.write("world", {"minute": 6 * WORLD.DAY, "visits": 1}), "write a legacy save without sightings")
	var legacy := WORLD.new()
	root.add_child(legacy)
	legacy.open_world(directory, false)
	_check(legacy.region_sightings.is_empty(), "legacy world save restores with no region sightings")
	legacy.free()
	reopened.free()
	world.free()
	camera.free()
	for file_name in DirAccess.get_files_at(directory):
		DirAccess.remove_absolute(directory.path_join(file_name))
	DirAccess.remove_absolute(directory)

func _check(condition: bool, label: String) -> void:
	if condition:
		passed += 1
		print("PASS ", label)
	else:
		failed += 1
		push_error("FAIL " + label)
