extends SceneTree

var failures := 0

func _initialize() -> void:
	await process_frame
	var glade := preload("res://glade.tscn").instantiate()
	root.add_child(glade)
	await process_frame
	var world: GladeWorld = glade.world
	world._interactive = false
	world.minute = 720
	world._refresh_decor()
	var feedback: GladePropFeedback = world.terrain.prop_feedback
	feedback.set_process(false)
	var hut := world.get_node("HimpHut") as Sprite2D
	var oak: Sprite2D = feedback._foreground_oak
	var himp: GladeResident = world.cast[0]
	var pip: GladeResident = world.cast[1]
	var camera := glade.get_node("GladeCamera") as Camera2D
	camera.zoom = Vector2.ONE * 2.0
	camera.position = Vector2(126, 180)
	camera.force_update_scroll()
	for actor: GladeResident in world.cast:
		actor.position = Vector2(250, 175)
	check(world.y_sort_enabled and hut.get_parent() == world
		and oak.get_parent().get_parent() == world and himp.get_parent() == world,
		"the two foreground props and residents share a feet-sorted parent")
	check(hut.z_index == himp.z_index and (oak.get_parent() as Node2D).z_index == himp.z_index,
		"foreground props and residents are at the same sort depth")

	himp.position = Vector2(144, 84)
	feedback._process(0.05)
	check(hut.modulate.a < 1.0 and hut.modulate.a > GladePropFeedback.COVERED_ALPHA,
		"an opaque roof over a resident behind it eases toward the fade")
	pip.position = Vector2(151, 86)
	himp.position = Vector2(144, 116)
	feedback._process(0.8)
	check(is_equal_approx(hut.modulate.a, GladePropFeedback.COVERED_ALPHA),
		"the remaining resident behind the hut keeps it faded")
	await capture("hut-faded")

	pip.position = Vector2(250, 175)
	feedback._process(0.8)
	check(is_equal_approx(hut.modulate.a, 1.0), "moving in front restores the hut")
	await capture("hut-front")
	for point: Vector2 in [Vector2(88, 80), Vector2(205, 80), Vector2(99, 46)]:
		himp.position = point
		feedback._process(0.8)
		check(is_equal_approx(hut.modulate.a, 1.0), "clear side or transparent corner at %s" % point)

	himp.position = Vector2(96, 320)
	check(not world.map_grid.is_point_solid(world._cell(himp.position)),
		"the pilot canopy overlaps a walkable point")
	feedback._process(0.8)
	check(is_equal_approx(oak.modulate.a, GladePropFeedback.COVERED_ALPHA),
		"the existing oak canopy fades over a resident at the walkable edge")
	camera.call("follow_resident", himp)
	await capture("oak-follow-faded")
	himp.position = Vector2(52, 344)
	feedback._process(0.8)
	check(is_equal_approx(oak.modulate.a, 1.0), "the oak recovers when the resident moves in front")

	world.minute = 1320
	world._refresh_decor()
	camera.call("stop_following")
	camera.position = Vector2(126, 180)
	camera.force_update_scroll()
	await capture("hut-night")
	print("Foreground fade smoke: %d failed" % failures)
	quit(1 if failures else 0)

func capture(label: String) -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or DisplayServer.get_name() == "headless":
		return
	await process_frame
	await RenderingServer.frame_post_draw
	var path := args[0].path_join(label + ".png")
	check(root.get_texture().get_image().save_png(path) == OK, "save capture " + label)

func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failures += 1
		push_error("FAIL " + label)
