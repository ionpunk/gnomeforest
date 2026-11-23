extends SceneTree

const GLADE := preload("res://glade.tscn")

var failed := 0

func _initialize() -> void:
	await process_frame
	var directory := "user://dev-tools-sun-angle-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1200, 760)
	root.add_child(viewport)
	var glade := GLADE.instantiate() as Control
	glade.settings_file.directory = directory
	viewport.add_child(glade)
	await process_frame
	await process_frame
	glade.world._interactive = false
	_check_override(glade)
	_check_natural_restore(glade)
	_check_not_saved(glade)
	for child in root.get_children():
		child.free()
	for path in DirAccess.get_files_at(directory):
		DirAccess.remove_absolute(directory.path_join(path))
	DirAccess.remove_absolute(directory)
	print("Dev tools sun angle smoke: %d failed" % failed)
	quit(1 if failed > 0 else 0)

func _check_override(glade: Control) -> void:
	var world: GladeWorld = glade.world
	var slider: HSlider = glade.dev_tools.sun_angle_slider
	check(slider.min_value == -90.0 and slider.max_value == 90.0,
		"the sun control covers both angle endpoints")
	var resident := _ground_resident(world)
	check(resident != null, "a ground resident is available for the directional shadow check")
	if resident == null:
		return
	var static_shadow: Sprite2D = world.terrain.daylight_shadow
	world.minute = 8 * world.DAY + 480
	world._refresh_decor()
	slider.set_value(-90.0)
	var contact_transform: Transform2D = resident.ground_shadow.transform
	var left_static: Transform2D = static_shadow.transform
	check(world.manual_sun_angle_active and is_equal_approx(world.manual_sun_angle_degrees, -90.0),
		"the left endpoint applies immediately as a transient override")
	check(resident.ground_shadow.position == GladeResident.SHADOW_OFFSET
		and resident.ground_shadow.transform == contact_transform,
		"resident contact shadows stay centered and unchanged at the left angle endpoint")
	slider.set_value(90.0)
	check(resident.ground_shadow.position == GladeResident.SHADOW_OFFSET
		and resident.ground_shadow.transform == contact_transform,
		"resident contact shadows remain unchanged at the right angle endpoint")
	check(static_shadow.transform[1].x > left_static[1].x,
		"static-scene shadows sweep right when the sun angle moves right")
	check(static_shadow.transform[1].y > 0.0,
		"the tree cast points away from the camera")
	check(glade.dev_tools.sun_angle_label.text.contains("90°"),
		"the displayed angle follows the slider")

func _check_natural_restore(glade: Control) -> void:
	var world: GladeWorld = glade.world
	world.minute = 12 * world.DAY + 720
	world._refresh_decor()
	glade.dev_tools.resume_natural_sun_angle()
	check(not world.manual_sun_angle_active and is_zero_approx(world.terrain.daylight_shadow.transform[1].x),
		"natural sun restores the clock-driven noon direction")
	check(glade.dev_tools.sun_angle_label.text.contains("natural"),
		"the angle label identifies the natural cycle after reset")

func _check_not_saved(glade: Control) -> void:
	var world: GladeWorld = glade.world
	world.persist()
	var before: Dictionary = world.journal.read("world")
	world.set_manual_sun_angle(-90.0)
	check(world.persist(), "the world remains saveable while a manual sun angle is active")
	var after: Dictionary = world.journal.read("world")
	before.erase("saved_at")
	after.erase("saved_at")
	before.erase("revision")
	after.erase("revision")
	check(before == after and not after.has("manual_sun_angle") and not after.has("sun_angle_override"),
		"manual sun adjustment does not change saved world data")

func _ground_resident(world: GladeWorld) -> GladeResident:
	for actor: Node in world.cast:
		if actor is GladeResident:
			return actor
	return null

func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failed += 1
		push_error("FAIL " + label)
