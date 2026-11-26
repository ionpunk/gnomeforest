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
	var nook := world.get_node("SharedRootNook") as Sprite2D
	var oak: Sprite2D = feedback._foreground_oak
	var old_growth := world.get_node("Terrain/OldGrowth") as TileMapLayer
	var himp: GladeResident = world.cast[0]
	var pip: GladeResident = world.cast[1]
	var camera := glade.get_node("GladeCamera") as Camera2D
	camera.zoom = Vector2.ONE * 2.0
	camera.position = Vector2(126, 180)
	camera.force_update_scroll()
	for actor: GladeResident in world.cast:
		actor.position = Vector2(250, 175)
	check(world.y_sort_enabled and hut.get_parent() == world and nook.get_parent() == world
		and oak.get_parent().get_parent() == world and himp.get_parent() == world,
		"foreground landmarks, pilot tree, and residents share a feet-sorted parent")
	check(hut.z_index == himp.z_index and nook.z_index == himp.z_index
		and (oak.get_parent() as Node2D).z_index == himp.z_index,
		"foreground props and residents are at the same sort depth")
	check(is_equal_approx(nook.global_position.y + nook.offset.y, 128.0),
		"the root nook keeps its original pixels while sorting at its foundation")
	var tall_tree_count := 0
	var small_tree_count := 0
	for prop: Dictionary in feedback.props:
		if prop.kind != &"tree":
			continue
		var sprite := prop.sprite as Sprite2D
		var atlas_texture := sprite.texture as AtlasTexture
		var pivot := prop.pivot as Node2D
		var parts := str(prop.key).split(":")
		var cell := Vector2i(int(parts[1]), int(parts[2]))
		for y in range(3):
			for x in range(3):
				check(old_growth.get_cell_source_id(cell + Vector2i(x, y)) < 0,
					"tree stamp %s is removed at %s" % [prop.key, cell + Vector2i(x, y)])
		if atlas_texture.region == GladePropFeedback.SMALL_GROUND_TREE_REGION:
			small_tree_count += 1
			check(pivot.get_parent() == feedback,
				"the compact snag stays on the forest-floor prop layer")
		else:
			tall_tree_count += 1
			check(pivot.get_parent() == world and pivot.z_index == himp.z_index,
				"large tree %s sorts with resident feet" % prop.key)
	check(tall_tree_count == 12 and small_tree_count == 1,
		"all twelve large trees and the single compact snag are classified")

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
	for tree_case: Array in [["tree:3:-3", "redwood"], ["tree:8:9", "willow"]]:
		var tree_prop: Dictionary = {}
		for candidate: Dictionary in feedback.props:
			if str(candidate.key) == tree_case[0]:
				tree_prop = candidate
				break
		check(not tree_prop.is_empty(), "%s tree is in the forest inventory" % tree_case[1])
		if tree_prop.is_empty():
			continue
		var tree_sprite := tree_prop.sprite as Sprite2D
		var tree_pivot := tree_prop.pivot as Node2D
		camera.call("stop_following")
		camera.position = tree_pivot.global_position
		camera.force_update_scroll()
		himp.position = tree_pivot.global_position + Vector2(0, -20)
		feedback._process(0.8)
		check(is_equal_approx(tree_sprite.modulate.a, GladePropFeedback.COVERED_ALPHA),
			"a resident behind the %s tree fades its opaque canopy" % tree_case[1])
		await capture("%s-behind" % tree_case[1])
		himp.position = tree_pivot.global_position + Vector2(0, 20)
		feedback._process(0.8)
		check(is_equal_approx(tree_sprite.modulate.a, 1.0),
			"a resident in front of the %s tree leaves it clear" % tree_case[1])
		await capture("%s-front" % tree_case[1])
		himp.position = tree_pivot.global_position + Vector2(72, -20)
		feedback._process(0.8)
		check(is_equal_approx(tree_sprite.modulate.a, 1.0),
			"a side approach outside the %s canopy does not fade it" % tree_case[1])
		await capture("%s-side" % tree_case[1])

	camera.position = nook.global_position
	camera.force_update_scroll()
	himp.position = nook.global_position + Vector2(-18, -20)
	feedback._process(0.8)
	check(is_equal_approx(nook.modulate.a, GladePropFeedback.COVERED_ALPHA),
		"a resident behind the root nook fades its overlapping opaque arch")
	await capture("root-nook-behind")
	himp.position = nook.global_position + Vector2(0, 20)
	feedback._process(0.8)
	check(is_equal_approx(nook.modulate.a, 1.0),
		"a resident in front of the root nook leaves it clear")
	await capture("root-nook-front")
	himp.position = nook.global_position + Vector2(48, -20)
	feedback._process(0.8)
	check(is_equal_approx(nook.modulate.a, 1.0),
		"a side approach outside the root nook does not fade it")
	await capture("root-nook-side")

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
