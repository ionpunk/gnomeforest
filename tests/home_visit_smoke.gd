extends SceneTree

const SCENE := preload("res://glade.tscn")
const WORLD := preload("res://scripts/world.gd")
const CAMERA := preload("res://scripts/glade_camera.gd")

var checks := 0
var failed := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	await process_frame
	var directory := "user://home-visit-smoke-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var glade := SCENE.instantiate()
	(glade.get("settings_file") as GladeJournal).directory = directory
	root.add_child(glade)
	await process_frame
	await process_frame
	var world: GladeWorld = glade.get("world") as GladeWorld
	world.set_process(false)
	(glade.get("thought_timer") as Timer).stop()
	var himp: GladeResident = world.cast[0]
	himp.intent = "rest"
	var context: Dictionary = world.perception(false)[0]
	var camera: Camera2D = glade.get("camera") as Camera2D
	var visit_layer: CanvasLayer = glade.get("home_visit_layer") as CanvasLayer
	var home_scene: TextureRect = glade.get("home_visit_scene") as TextureRect
	var home_presence: Label = glade.get("home_visit_presence") as Label
	var home_portrait: TextureRect = glade.get("home_visit_portrait") as TextureRect
	check(context.character.get("home") == "mushroom hut"
		and context.location.get("place") == "mushroom hut",
		"Himp's inference context names his home and current hut location")

	camera.call("follow_resident", himp)
	glade.call("_pick_map_point", WORLD.LANDMARKS.home)
	check(world.home_visit_open and visit_layer.visible,
		"clicking the hut entrance opens the interior view")
	check(camera.position.distance_to(WORLD.LANDMARKS.home) > 1.0,
		"entering the interior begins with a camera transition")
	await create_timer(0.4).timeout
	check(home_scene != null and home_scene.texture != null
		and home_scene.texture.get_size() == Vector2(128, 96),
		"the interior shows its target-size pixel-art illustration")
	check(home_scene != null and home_scene.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST
		and home_scene.size == Vector2(384, 288),
		"the illustration uses nearest filtering at an integer 3x scale")
	check(camera.call("followed_resident") == null
		and camera.position.distance_to(WORLD.LANDMARKS.home) < 1.0,
		"the camera hands off from following Himp to the home interior")
	check(home_presence.text == "Himp is home" and home_portrait.visible,
		"the interior shows Himp when he is at home")
	himp.intent = ""
	glade.call("_refresh_home_visit")
	check(home_presence.text == "Himp is outside" and not home_portrait.visible,
		"the interior does not place Himp inside while he is at the doorway")
	himp.intent = "rest"
	glade.call("_refresh_home_visit")
	var saved := world.journal.read("world")
	check(bool(saved.get("home_visit_open", false)),
		"the interior view state is saved")
	glade.call("_close_home_visit")
	check(not world.home_visit_open and world.journal.read("world").get("home_visit_open", true) == false,
		"exiting restores the exterior and saves that state")
	await create_timer(0.4).timeout
	check(camera.call("followed_resident") == himp,
		"exiting hands the camera back to the followed resident")
	glade.call("_pick_map_point", WORLD.LANDMARKS.home)
	glade.queue_free()
	await process_frame

	var reopened := SCENE.instantiate()
	(reopened.get("settings_file") as GladeJournal).directory = directory
	root.add_child(reopened)
	await process_frame
	await process_frame
	await create_timer(0.4).timeout
	var reopened_world: GladeWorld = reopened.get("world") as GladeWorld
	reopened_world.set_process(false)
	(reopened.get("thought_timer") as Timer).stop()
	var reopened_camera: Camera2D = reopened.get("camera") as Camera2D
	var reopened_layer: CanvasLayer = reopened.get("home_visit_layer") as CanvasLayer
	check(reopened_world.home_visit_open and reopened_layer.visible
		and reopened_camera.position.distance_to(WORLD.LANDMARKS.home) < 1.0,
		"reopening restores the interior view at the hut")
	reopened.call("_close_home_visit")
	await create_timer(0.4).timeout
	check(not reopened_world.home_visit_open
		and reopened_camera.zoom.x >= CAMERA.MIN_ZOOM
		and reopened_camera.position.distance_to(WORLD.LANDMARKS.home) > 1.0,
		"exiting a restored interior returns to a valid exterior camera")
	reopened.queue_free()
	await process_frame
	var exterior := SCENE.instantiate()
	(exterior.get("settings_file") as GladeJournal).directory = directory
	root.add_child(exterior)
	await process_frame
	await process_frame
	var exterior_world: GladeWorld = exterior.get("world") as GladeWorld
	var exterior_camera: Camera2D = exterior.get("camera") as Camera2D
	exterior_world.set_process(false)
	(exterior.get("thought_timer") as Timer).stop()
	check(not exterior_world.home_visit_open
		and exterior_camera.zoom.x >= CAMERA.MIN_ZOOM,
		"reopening after exit restores the exterior state")
	exterior.queue_free()
	await process_frame
	print("Home visit smoke: %d passed, %d failed" % [checks - failed, failed])
	quit(1 if failed > 0 else 0)

func check(condition: bool, label: String) -> void:
	checks += 1
	if condition:
		print("PASS ", label)
	else:
		failed += 1
		push_error("FAIL " + label)
