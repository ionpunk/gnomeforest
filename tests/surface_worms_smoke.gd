extends SceneTree

const WORLD := preload("res://scripts/world.gd")
const WORMS := preload("res://scripts/surface_worms.gd")

var failed := 0

func _initialize() -> void:
	await process_frame
	if not _check_worms():
		failed += 1
	print("Surface worm smoke: %d failed" % failed)
	quit(1 if failed > 0 else 0)

func _check_worms() -> bool:
	var directory := "user://surface-worms-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var world := WORLD.new()
	root.add_child(world)
	world.open_world(directory, false)
	var worms := world.surface_worms
	check(not worms.visible and not worms.is_processing(), "worms start underground on a dry day")
	var sprites: Array[AnimatedSprite2D] = worms.worms
	check(sprites.size() == 7 and worms.get_child_count() == sprites.size() and world.cast.size() == 10 + VillagerCast.ids().size(),
		"seven ambient sprites add no collision nodes or resident entries")
	var frames := sprites[0].sprite_frames
	check(frames.get_frame_count(&"wriggle") == WORMS.WRIGGLE_FRAMES
		and frames.get_frame_count(&"burrow") == WORMS.BURROW_MINUTES,
		"the shared strip provides six crawl poses and six retraction poses")
	var shared_pixel_art := true
	for sprite in sprites:
		shared_pixel_art = shared_pixel_art and sprite.sprite_frames == frames and sprite.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST
	check(shared_pixel_art, "each worm reuses the same nearest-filtered frames")
	check(_check_pixel_frames(frames), "the pixel frames have transparent margins, hard alpha, motion, and a fixed pivot")
	var rain_end := 5 * WORLD.DAY
	_set_minute(world, rain_end - 1)
	check(worms.visible and worms.state == WORMS.State.IN_RAIN and worms.is_processing(),
		"drizzle brings the worms out and starts their animation")
	check(sprites[0].is_playing() and sprites[0].animation == &"wriggle" and sprites[1].frame != sprites[0].frame,
		"surface worms play the shared wriggle with staggered starting frames")
	var original_position := sprites[0].position
	worms._process(1.0)
	check(sprites[0].position != original_position and sprites[0].position.distance_to(WORMS.GROUND_SPOTS[0]) < 9.0,
		"the sprite wanders within the original ground-spot radius")
	_set_minute(world, rain_end)
	check(worms.visible and worms.state == WORMS.State.AFTER_RAIN and worms.exposed_length == 1.0,
		"worms stay fully exposed as the rain stops")
	check(sprites[0].is_playing() and sprites[0].animation == &"wriggle", "the wriggle continues while fully exposed after rain")
	_set_minute(world, rain_end + WORMS.AFTER_RAIN_MINUTES - 4)
	var early_burrow := sprites[0].frame
	_set_minute(world, rain_end + WORMS.AFTER_RAIN_MINUTES - 1)
	check(worms.visible and worms.exposed_length > 0.0 and worms.exposed_length < 1.0,
		"worms visibly retract near the end of the wet ground interval")
	check(sprites[0].animation == &"burrow" and sprites[0].frame > early_burrow
		and sprites[0].frame == WORMS.BURROW_MINUTES - 1 and not sprites[0].is_playing(),
		"burrowing picks a shorter pixel frame from world minutes")
	_set_minute(world, rain_end + WORMS.AFTER_RAIN_MINUTES)
	check(not worms.visible and worms.state == WORMS.State.UNDERGROUND and not worms.is_processing(),
		"worms return underground at the end of the interval")
	check(not sprites[0].is_visible_in_tree() and not sprites[0].is_playing(), "underground sprites stop animating and are hidden")
	_set_minute(world, 3 * WORLD.DAY)
	check(not worms.visible, "a dry day after mist alone does not bring up worms")
	_set_minute(world, 7 * WORLD.DAY + 5)
	check(worms.visible and worms.state == WORMS.State.AFTER_RAIN,
		"drizzle at the end of the weather week leaves worms on the surface at the start of the next week")
	check(world.persist(), "save a short time after drizzle ends")
	world.free()
	var reopened := WORLD.new()
	root.add_child(reopened)
	reopened.open_world(directory, false)
	check(reopened.surface_worms.visible and reopened.surface_worms.state == WORMS.State.AFTER_RAIN,
		"reopening after rain restores the surface interval from world time")
	reopened.free()
	return true

func _set_minute(world: GladeWorld, minute: int) -> void:
	world.minute = minute
	world._refresh_decor()

func _check_pixel_frames(frames: SpriteFrames) -> bool:
	var first := frames.get_frame_texture(&"wriggle", 0) as AtlasTexture
	var strip := first.atlas.get_image()
	var expected_size := Vector2i(WORMS.FRAME_SIZE.x * (WORMS.WRIGGLE_FRAMES + WORMS.BURROW_MINUTES), WORMS.FRAME_SIZE.y)
	if strip.get_size() != expected_size:
		return false
	var unique_wriggles: Array[PackedByteArray] = []
	var prior_width := WORMS.FRAME_SIZE.x
	for clip in [&"wriggle", &"burrow"]:
		for index in frames.get_frame_count(clip):
			var frame_texture := frames.get_frame_texture(clip, index) as AtlasTexture
			if not frame_texture.filter_clip or frame_texture.atlas != first.atlas:
				return false
			var image := strip.get_region(Rect2i(frame_texture.region))
			if image.get_pixelv(Vector2i(WORMS.HEAD_PIXEL)).a != 1.0:
				return false
			if not Rect2i(Vector2i.ONE, WORMS.FRAME_SIZE - Vector2i.ONE * 2).encloses(image.get_used_rect()):
				return false
			for y in image.get_height():
				for x in image.get_width():
					var alpha := image.get_pixel(x, y).a
					if alpha != 0.0 and alpha != 1.0:
						return false
			if clip == &"wriggle":
				if image.get_data() in unique_wriggles:
					return false
				unique_wriggles.append(image.get_data())
			else:
				var width := image.get_used_rect().size.x
				if width >= prior_width:
					return false
				prior_width = width
	return true

func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failed += 1
		push_error("FAIL " + label)
