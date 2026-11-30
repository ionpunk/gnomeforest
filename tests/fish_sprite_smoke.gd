extends SceneTree

const FISH := preload("res://scripts/pond_fish.gd")
const POND := preload("res://scripts/glade_pond.gd")
const SHEET := preload("res://art/fish.png")

var failed := 0
var directory := "user://fish-sprite-%d" % Time.get_ticks_usec()

func _initialize() -> void:
	await process_frame
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	await _check_fish()
	for path in DirAccess.get_files_at(directory):
		DirAccess.remove_absolute(directory.path_join(path))
	DirAccess.remove_absolute(directory)
	print("Fish sprite smoke: %d failed" % failed)
	quit(1 if failed > 0 else 0)

func _check_fish() -> void:
	var world := GladeWorld.new()
	root.add_child(world)
	world.open_world(directory, false)
	var fish := world.get_node("Ripple") as FISH
	check(fish.id == "ripple" and fish.label == "Ripple" and fish.species == "fish" and fish.spot == FISH.DEFAULT_HABITAT,
		"Ripple loads the fish sheet at his pond habitat")
	check(fish.offset == Vector2.ZERO and fish.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST,
		"Ripple keeps his centred pivot and pixel texture filtering")
	check(SHEET.get_size() == Vector2(96, 128), "the fish sheet uses four rows and three 32 x 32 columns")
	var sheet := SHEET.get_image()
	var unique_poses: Array[PackedByteArray] = []
	for row in GladeResident.ROWS.size():
		var direction: String = GladeResident.ROWS[row]
		var idle := fish.sprite_frames.get_frame_texture("idle_" + direction, 0) as AtlasTexture
		var swim := "walk_" + direction
		check(idle.atlas == SHEET and idle.region == Rect2(32, row * 32, 32, 32)
			and fish.sprite_frames.get_frame_count("idle_" + direction) == 1
			and fish.sprite_frames.get_frame_count(swim) == 4,
			"%s idle uses the middle column and swim has four frames" % direction)
		var expected_columns := [0, 1, 2, 1]
		var valid_cycle := true
		for index in expected_columns.size():
			var pose := fish.sprite_frames.get_frame_texture(swim, index) as AtlasTexture
			valid_cycle = valid_cycle and pose.atlas == SHEET and pose.filter_clip \
				and pose.region == Rect2(expected_columns[index] * 32, row * 32, 32, 32)
		check(valid_cycle, "%s swim cycles through the columns 0, 1, 2, 1" % direction)
		var visible_poses := true
		for column in 3:
			var image := sheet.get_region(Rect2i(column * 32, row * 32, 32, 32))
			visible_poses = visible_poses and image.get_used_rect().size.x > 0
			var data := image.get_data()
			if not (data in unique_poses):
				unique_poses.append(data)
		check(visible_poses, "%s has a visible fish in all three poses" % direction)
	check(unique_poses.size() >= 6, "the sheet holds distinct artwork across poses and directions")

	var portrait := fish.portrait_texture()
	var portrait_image := portrait.get_image()
	var used := portrait_image.get_used_rect()
	check(portrait != null and portrait_image.get_size() == Vector2i(GladeResident.PORTRAIT_CANVAS)
		and used.size.x > 0 and used.size.y > 0 and used.end.y <= GladeResident.PORTRAIT_GROUND_ROW + 1
		and portrait == fish.portrait_texture(),
		"Ripple's portrait is a non-empty framed 32 x 32 image, cached")
	var side := fish.sprite_frames.get_frame_texture("idle_right", 0).get_image().get_used_rect()
	check(used.size == side.size, "the portrait frames the right-facing idle pose without cropping")

	# Swimming: a move to the right selects walk_right, and the frames advance over time.
	fish.spot = fish.spot + Vector2(6, 0)
	fish.step_visual(0.05)
	check(fish.animation == &"walk_right" and fish.facing == "right", "Ripple visibly picks the swim animation facing his heading")
	fish.play("walk_right")
	var seen := {}
	for tick in 40:
		seen[fish.frame] = true
		await create_timer(0.05).timeout
	check(seen.size() >= 3, "the swim animation advances through its frames")
	fish.spot = fish.position
	fish.step_visual(0.05)
	check(fish.animation == &"idle_right", "Ripple settles into the matching idle when he stops")

	# Bounds and habitat stay in the pond.
	var area_is_water := true
	for stop in FISH.SWIM_STOPS + [FISH.DEFAULT_HABITAT, FISH.SHALLOWS]:
		area_is_water = area_is_water and FISH.SWIM_BOUNDS.has_point(stop) and POND.contains_water(stop)
	var safe_area := Rect2i(FISH.SWIM_BOUNDS.grow(13))
	for y in range(safe_area.position.y, safe_area.end.y + 1):
		for x in range(safe_area.position.x, safe_area.end.x + 1):
			area_is_water = area_is_water and POND.contains_water(Vector2(x, y))
	check(area_is_water, "swim stops, habitat and the sprite overhang stay in the pond water")
	var stays := true
	var intents := ["pond_swim", "pond_feed", "pond_rest"]
	for tick in 120:
		var choice: String = intents[(tick / 20) % intents.size()]
		if world.ready_for_decision(fish):
			world.apply_thoughts({fish.id: {"thought": "At the pond.", "action": choice}}, {fish.id: [choice]})
		world.advance()
		fish.step_visual(GladeWorld.STEP * 0.35)
		stays = stays and FISH.SWIM_BOUNDS.has_point(fish.spot) and POND.contains_water(fish.position)
	check(stays, "swimming keeps Ripple inside the swim bounds and the water")
	world.free()

func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failed += 1
		push_error("FAIL " + label)
