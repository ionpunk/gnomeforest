extends SceneTree

const WORLD := preload("res://scripts/world.gd")
const FROG := preload("res://art/frog.png")

var failed := 0

func _initialize() -> void:
	await process_frame
	if not _check_moss():
		failed += 1
	print("Moss sprite smoke: %d failed" % failed)
	quit(1 if failed > 0 else 0)

func _check_moss() -> bool:
	var world := WORLD.new()
	root.add_child(world)
	world.open_world("user://moss-sprite-%d" % Time.get_ticks_usec(), false)
	var moss := world._conversation_resident("moss")
	check(moss.id == "moss" and moss.label == "Moss" and moss.species == "frog" and moss.spot == WORLD.LANDMARKS.marsh,
		"the new art loads on Moss at his existing marsh home")
	check(moss.offset == Vector2(0, -11) and moss.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST,
		"Moss keeps his existing ground pivot and pixel texture filtering")
	check(FROG.get_size() == Vector2(96, 128), "the sprite still uses four rows and three 32 × 32 columns")
	var texture := FROG.get_image()
	var motions := [Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT, Vector2.UP]
	for row in GladeResident.ROWS.size():
		var direction: String = GladeResident.ROWS[row]
		var idle := moss.sprite_frames.get_frame_texture("idle_" + direction, 0) as AtlasTexture
		var walk := "walk_" + direction
		check(idle.atlas == FROG and idle.region == Rect2(32, row * 32, 32, 32)
			and moss.sprite_frames.get_frame_count(walk) == 4,
			"%s idle and walk still use Moss's existing atlas slots" % direction)
		var expected_columns := [0, 1, 2, 1]
		var valid_cycle := true
		for index in expected_columns.size():
			var pose := moss.sprite_frames.get_frame_texture(walk, index) as AtlasTexture
			valid_cycle = valid_cycle and pose.atlas == FROG and pose.filter_clip
			valid_cycle = valid_cycle and pose.region == Rect2(expected_columns[index] * 32, row * 32, 32, 32)
		check(valid_cycle, "%s walk uses the same four-step pose order" % direction)
		var unique_poses: Array[PackedByteArray] = []
		var grounded_and_centered := true
		for column in 3:
			var image := texture.get_region(Rect2i(column * 32, row * 32, 32, 32))
			var bounds := image.get_used_rect()
			# Column 0 is the airborne hop pose (variant-k sheet); the others stand on the ground row.
			if column == 0:
				grounded_and_centered = grounded_and_centered and bounds.end.y <= 29
			else:
				grounded_and_centered = grounded_and_centered and bounds.end.y in [28, 29]
			grounded_and_centered = grounded_and_centered and absi(bounds.get_center().x - 16) <= 2
			if not (image.get_data() in unique_poses):
				unique_poses.append(image.get_data())
		check(grounded_and_centered and unique_poses.size() == 3,
			"%s has three distinct poses with a shared ground and center" % direction)
		# Non-fish residents walk their trail; the walk presentation comes from the path, not spot changes.
		moss.trail.assign([moss.spot + motions[row] * 8.0])
		moss.advance_trail(0.05)
		check(moss.animation == StringName(walk), "Moss visibly chooses the %s walking animation" % direction)
		moss.trail.clear()
		moss.spot = moss.position
		moss.reset_visual_position()
		moss.step_visual(0.05, 0.0)
		check(moss.animation == StringName("idle_" + direction), "Moss returns to the matching %s idle" % direction)
	moss.hunger = 60.0
	check(world._can_do(moss, "forage_insects"), "redrawn Moss can forage for insects")
	moss.intent = "forage_insects"
	world._arrive(moss)
	check(moss.hunger < 10.0, "Moss still satisfies his hunger by catching an insect")
	world.free()
	return true

func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failed += 1
		push_error("FAIL " + label)
