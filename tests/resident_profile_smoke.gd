extends SceneTree

const GLADE := preload("res://glade.tscn")
const EXPECTED_ABILITIES := ["Tends carrots", "Grazes clover", "root den", "Catches insects",
	"catches midges", "deep forest trail", "birch trail", "Rocky Ridge", "Berry Thicket"]

var failed := 0

func _initialize() -> void:
	await process_frame
	if not await _check_profiles():
		failed += 1
	print("Resident profile smoke: %d failed" % failed)
	quit(1 if failed > 0 else 0)

func _check_profiles() -> bool:
	var directory := "user://resident-profile-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var earlier := GladeWorld.new()
	root.add_child(earlier)
	earlier.open_world(directory, false)
	earlier.cast[0].hunger = 73.0
	check(earlier.persist(), "save existing world data before reopening the profile")
	earlier.free()
	var journal := GladeJournal.new()
	journal.directory = directory
	var original := journal.read("world")
	original.saved_at = Time.get_unix_time_from_system() + 3600.0
	check(not original.actors.himp.has("personality") and journal.write("world", original),
		"prepare a legacy resident without saved profile fields")
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1200, 760)
	root.add_child(viewport)
	var glade := GLADE.instantiate()
	glade.settings_file.directory = directory
	viewport.add_child(glade)
	glade.world._interactive = false
	await process_frame
	check(glade.world.visits == int(original.visits) + 1 and glade.brain.settings.mode == 0
		and is_equal_approx(glade.world.cast[0].hunger, 73.0), "an older save restores in offline mode with its live needs")
	var ratings: Array[String] = []
	for window: Vector2i in [Vector2i(1200, 760), Vector2i(1600, 900)]:
		viewport.size = window
		await process_frame
		for index in 9:  # the original nine; villagers have their own bios
			var resident: GladeResident = glade.world.cast[index]
			glade.portrait_buttons[index].pressed.emit()
			glade.resident_tabs.current_tab = 1
			await process_frame
			await process_frame
			_check_panel(glade, resident, index, window)
			if window.x == 1200:
				ratings.append(glade.resident_attributes["Chattiness"].text)
	check(ratings == ["4 / 5", "5 / 5", "2 / 5", "3 / 5", "1 / 5", "2 / 5", "2 / 5",
		"3 / 5", "4 / 5"], "chattiness is authored individually on the common 1–5 scale")
	var resident: GladeResident = glade.world.cast[3]
	glade._open_resident(3)
	resident.set_meta("nocturnal_schedule", true)
	glade._refresh()
	check(glade.resident_attributes["Nocturnal"].text == "Yes", "the schedule field reflects the resident's simulation flag")
	var unprofiled := GladeResident.new()
	unprofiled.id = "unprofiled"
	check(unprofiled.profile_rating("Openness") == 3 and unprofiled.profile_abilities() == "Follows local routines",
		"unknown residents use neutral ratings and a generic ability description")
	unprofiled.free()
	_check_tabs(viewport, glade)
	viewport.free()
	return true

func _check_panel(glade: Control, resident: GladeResident, index: int, window: Vector2i) -> void:
	var attributes: Dictionary[String, Label] = glade.resident_attributes
	check(glade.resident_portrait.is_visible_in_tree() and glade.resident_portrait.texture == resident.portrait_texture(),
		"%s uses its species-appropriate portrait at %s" % [resident.label, window])
	check(attributes["Species"].text == resident.species.capitalize() and attributes["Abilities"].text.contains(EXPECTED_ABILITIES[index]),
		"%s shows its own species and offline abilities" % resident.label)
	var expected_nocturnal := "Yes" if bool(resident.get_meta("nocturnal_schedule", false)) else "No"
	check(attributes["Nocturnal"].text == expected_nocturnal and attributes["Movement speed"].text == "Up to %.0f px/s" % resident.movement_speed(),
		"%s shows its actual schedule and species-specific speed with units" % resident.label)
	var expected_traits := 0
	for trait_name in GladeResident.PROFILE_TRAITS:
		var rating := resident.profile_rating(trait_name)
		if rating >= 1 and rating <= 5 and attributes[trait_name].text == "%d / 5" % rating:
			expected_traits += 1
	check(expected_traits == 6, "%s shows chattiness and all five rated personality traits" % resident.label)
	var panel: Rect2 = glade.resident_panel.get_global_rect()
	var safe_area := Rect2(Vector2(17, 17), Vector2(window) - Vector2(34, 34))
	var page := glade.resident_tabs.get_child(1) as ScrollContainer
	var fitted := safe_area.encloses(panel) and panel.encloses(page.get_global_rect())
	for value in attributes.values():
		fitted = fitted and value.is_visible_in_tree()
	fitted = fitted and page.get_v_scroll_bar().max_value > 0.0
	check(fitted, "%s's scrollable attribute table and panel fit at %s" % [resident.label, window])

func _check_tabs(viewport: Viewport, glade: Control) -> void:
	var tabs: TabContainer = glade.resident_tabs
	var titles: Array[String] = []
	for index in tabs.get_tab_count():
		titles.append(tabs.get_tab_title(index))
	check(titles == ["Stats", "Attributes", "Thoughts", "Journal"],
		"ephemeral stats and resident attributes have separate tabs")
	var bar := tabs.get_tab_bar()
	tabs.current_tab = 0
	bar.grab_focus()
	var right := InputEventKey.new()
	right.keycode = KEY_RIGHT
	right.pressed = true
	viewport.push_input(right, true)
	check(tabs.current_tab == 1 and bar.has_focus() and glade.resident_portrait.is_visible_in_tree(),
		"keyboard navigation switches to Attributes while keeping the selected portrait")
	tabs.current_tab = 0
	check(glade.activity.is_visible_in_tree() and glade.mood.is_visible_in_tree()
		and glade.hunger_label.is_visible_in_tree(), "the first tab keeps current activity, mood, and hunger")

func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failed += 1
		push_error("FAIL " + label)
