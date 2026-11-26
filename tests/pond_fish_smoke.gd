extends SceneTree

const FISH := preload("res://scripts/pond_fish.gd")
const POND := preload("res://scripts/glade_pond.gd")
const GLADE := preload("res://glade.tscn")
const FEED_EVENT := "Ripple caught a midge in the pond shallows."

var failed := 0
var directory := "user://pond-fish-%d" % Time.get_ticks_usec()

func _initialize() -> void:
	await process_frame
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	_check_offline_routines()
	_check_save_and_reopen()
	await _check_roster()
	for path in DirAccess.get_files_at(directory):
		DirAccess.remove_absolute(directory.path_join(path))
	DirAccess.remove_absolute(directory)
	print("Pond fish smoke: %d failed" % failed)
	quit(1 if failed else 0)

func _check_offline_routines() -> void:
	var world := _open_world()
	var fish := world.get_node("Ripple") as FISH
	check(fish in world.cast and fish.species == "fish" and fish.spot == FISH.DEFAULT_HABITAT,
		"Ripple joins the selectable cast at his pond habitat")
	var down_size := _fish_pose_size(fish, "walk_down")
	var up_size := _fish_pose_size(fish, "walk_up")
	var left_size := _fish_pose_size(fish, "walk_left")
	var right_size := _fish_pose_size(fish, "walk_right")
	check(down_size.y > down_size.x and up_size.y > up_size.x
		and left_size.x > left_size.y and right_size.x > right_size.y,
		"vertical fish use overhead north/south artwork while horizontal poses retain their direction")
	check(down_size.x <= 17 and up_size.x <= 17,
		"all north/south swim poses keep their narrower native-pixel silhouette")
	var safe_area := Rect2i(FISH.SWIM_BOUNDS.grow(13))
	var area_is_water := true
	for y in range(safe_area.position.y, safe_area.end.y + 1):
		for x in range(safe_area.position.x, safe_area.end.x + 1):
			area_is_water = area_is_water and POND.contains_water(Vector2(x, y))
	check(area_is_water, "the convex swim bounds and sprite overhang fit inside the shoreline")
	check(world.map_grid.is_point_solid(world._cell(fish.spot)),
		"terrestrial navigation keeps the swim area blocked")
	var context: Array[Dictionary] = world.perception(false).filter(func(actor: Dictionary) -> bool:
		return actor.id == fish.id)
	check(context.size() == 1 and context[0].offered_actions.size() == 3 and "pond_swim" in context[0].offered_actions,
		"Ripple receives thought context without terrestrial action offers")
	world.apply_thoughts({fish.id: {"thought": "I can see ripples.", "action": "social"}}, {fish.id: ["social"]})
	world._choose(fish, "den")
	check(fish.thought == "I can see ripples." and fish.intent.is_empty() and fish.trail.is_empty(),
		"stale model and direct walking requests cannot route Ripple onto land")
	var routine_positions := {}
	var stays_in_water := true
	var fed := false
	var rested_at_home := false
	var decisions := ["pond_swim", "pond_feed", "pond_rest"]
	var issued := 0
	for tick in GladeWorld.DAY * 2:
		if world.ready_for_decision(fish):
			var choice: String = decisions[issued % decisions.size()]
			world.apply_thoughts({fish.id: {"thought": "At the pond.", "action": choice}}, {fish.id: [choice]})
			issued += 1
		world.advance()
		fish.step_visual(GladeWorld.STEP * 0.35)
		stays_in_water = stays_in_water and fish.trail.is_empty() and FISH.SWIM_BOUNDS.has_point(fish.spot) \
			and POND.contains_water(fish.position) and world.map_grid.is_point_solid(world._cell(fish.spot))
		if fish.intent == "pond_swim":
			routine_positions[fish.spot] = true
		if fish.intent == "pond_feed" and fish.spot == FISH.SHALLOWS and fish.hunger < 10.0:
			fed = world.events.any(func(event: Dictionary) -> bool: return event.text == FEED_EVENT)
		if fish.intent == "pond_rest" and fish.spot == fish.habitat:
			rested_at_home = true
	check(stays_in_water and routine_positions.size() >= FISH.SWIM_STOPS.size(),
		"two offline days exercise roaming and interpolation without a land route")
	check(fed and rested_at_home, "Ripple catches prey in the shallows and shelters at his pond habitat overnight")
	world.free()

func _check_save_and_reopen() -> void:
	var original := _open_world()
	var fish := original.get_node("Ripple") as FISH
	fish.habitat = Vector2(840, 85)
	original._choose(fish, "pond_swim")
	original.advance()
	check(fish.intent == "pond_swim" and fish.spot != FISH.SWIM_STOPS[0] and original.persist(),
		"save Ripple partway through a swim with a distinct habitat")
	var journal := GladeJournal.new()
	journal.directory = directory
	var saved := journal.read("world")
	saved.saved_at = Time.get_unix_time_from_system() + 3600.0
	check(saved.actors.ripple.habitat == [840.0, 85.0] and journal.write("world", saved),
		"the journal stores Ripple's habitat coordinates independently from his moving position")
	var reopened := _open_world()
	var fish_again := reopened.get_node("Ripple") as FISH
	check(fish_again.spot.is_equal_approx(fish.spot) and fish_again.position == fish_again.spot
		and fish_again.habitat == fish.habitat and fish_again.thought == fish.thought,
		"reopening restores Ripple's saved location, habitat, and thought")
	var same_routine := true
	for tick in 180:
		original.advance()
		reopened.advance()
		same_routine = same_routine and fish_again.spot.is_equal_approx(fish.spot) and fish_again.intent == fish.intent \
			and is_equal_approx(fish_again.hunger, fish.hunger) and fish_again.until == fish.until
	check(same_routine, "a reopened mid-swim follows the same offline route, needs, and routine timing")
	reopened.free()
	original.free()

	var fish_state: Dictionary = saved.actors.ripple
	saved.actors.erase("ripple")
	check(journal.write("world", saved), "prepare an older journal with no fish entry")
	var legacy := _open_world()
	var legacy_fish := legacy.get_node("Ripple") as FISH
	check(legacy_fish.spot == FISH.DEFAULT_HABITAT and legacy_fish.habitat == FISH.DEFAULT_HABITAT
		and legacy.cast[0].spot == Vector2(saved.actors.himp.x, saved.actors.himp.y),
		"an older journal adds Ripple without disturbing the existing cast")
	legacy.free()

	fish_state.merge({"x": 144, "y": 120, "habitat": [144, 120], "trail": [[144, 120]], "intent": "den"}, true)
	saved.actors.ripple = fish_state
	check(journal.write("world", saved), "prepare a fish entry with invalid land coordinates")
	var recovered := _open_world()
	var recovered_fish := recovered.get_node("Ripple") as FISH
	check(recovered_fish.habitat == FISH.DEFAULT_HABITAT and recovered_fish.spot == FISH.DEFAULT_HABITAT
		and recovered_fish.trail.is_empty() and recovered_fish.intent.is_empty(),
		"reopening rejects out-of-habitat spawn points and invalid saved land routes")
	recovered.free()

func _check_roster() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1200, 760)
	root.add_child(viewport)
	var glade := GLADE.instantiate()
	glade.settings_file.directory = directory
	viewport.add_child(glade)
	glade.world._interactive = false
	var fish := glade.world.get_node("Ripple") as FISH
	var index: int = glade.world.cast.find(fish)
	var portrait: Button = glade.portrait_buttons[index]
	for window: Vector2i in [Vector2i(1200, 760), Vector2i(1600, 900)]:
		viewport.size = window
		await process_frame
		await process_frame
		var panel: Rect2 = glade.portrait_panel.get_global_rect()
		var visible_roster: Array[String] = []
		var buttons_fit := true
		for button: Button in glade.portrait_buttons:
			buttons_fit = buttons_fit and button.is_visible_in_tree() and panel.encloses(button.get_global_rect())
			if button.visible:
				visible_roster.append(button.text)
		var safe_area := Rect2(Vector2(17, 17), Vector2(window) - Vector2(34, 34))
		check(buttons_fit and safe_area.encloses(panel) and not panel.intersects(glade.minimap.get_global_rect())
			and visible_roster.slice(0, 4) == ["Himp", "Fluffy", "Bramble", "Moss"] and "Ripple" in visible_roster,
			"Ripple and the original residents fit in the roster at %s" % window)
		portrait.pressed.emit()
		glade.resident_tabs.current_tab = 0
		await process_frame
		check(glade.selected == index and glade.resident_panel.visible and portrait.button_pressed
			and glade.resident_attributes["Species"].text == "Fish"
			and glade.resident_attributes["Movement speed"].text == "Up to 24 px/s"
			and portrait.icon == fish.sprite_frames.get_frame_texture("idle_right", 0)
			and glade.resident_portrait.texture == portrait.icon
			and safe_area.encloses(glade.resident_panel.get_global_rect()),
			"Ripple's roster button opens his swimming stats and side portrait at %s" % window)
		glade.close_resident_button.pressed.emit()
		check(portrait.has_focus(), "closing Ripple's details returns focus to his portrait at %s" % window)
		glade._pick_map_point(fish.position + Vector2(0, 7))
		check(glade.selected == index and glade.resident_panel.visible,
			"selecting the fish in the water opens his details at %s" % window)
	viewport.free()

func _open_world() -> GladeWorld:
	var world := GladeWorld.new()
	root.add_child(world)
	world.open_world(directory, false)
	return world

func _fish_pose_size(fish: GladeResident, animation: StringName) -> Vector2i:
	var maximum := Vector2i.ZERO
	for frame_index in fish.sprite_frames.get_frame_count(animation):
		var texture := fish.sprite_frames.get_frame_texture(animation, frame_index) as AtlasTexture
		var source := texture.atlas.get_image()
		var frame := source.get_region(Rect2i(texture.region.position, texture.region.size))
		var bounds := frame.get_used_rect()
		maximum.x = maxi(maximum.x, bounds.size.x)
		maximum.y = maxi(maximum.y, bounds.size.y)
	return maximum

func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failed += 1
		push_error("FAIL " + label)
