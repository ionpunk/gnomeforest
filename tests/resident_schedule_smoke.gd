extends SceneTree

const WORLD := preload("res://scripts/world.gd")
const GLADE := preload("res://glade.tscn")

var failed := 0

func _initialize() -> void:
	await process_frame
	var directory := "user://resident-schedule-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var world: GladeWorld = WORLD.new()
	root.add_child(world)
	world.open_world(directory, false)
	var himp: GladeResident = world.cast[0]
	var pip: GladeResident = world.cast[1]
	var bramble: GladeResident = world.cast[2]
	var moss: GladeResident = world.cast[3]
	var ripple: GladeResident = world.cast[4]
	for actor: GladeResident in world.cast:
		var hint: String = world.typical_schedule_hint(actor)
		check(hint.begins_with("Usually ") and not hint.is_empty(),
			"%s receives a typical schedule window" % actor.label)
	check(world.typical_schedule_hint(himp).contains("Himp tends the garden"),
		"Himp's morning hint reflects his usual garden routine")
	check(world.typical_schedule_hint(ripple).contains("Ripple swims"),
		"Ripple receives a pond-specific schedule")

	world.minute = 9 * 60 + 59
	check(world.typical_schedule_hint(himp).contains("06:00–10:00"),
		"Himp's garden window holds through 09:59")
	world.minute = 10 * 60
	check(world.typical_schedule_hint(himp).contains("10:00–14:00")
		and world.typical_schedule_hint(himp).contains("meeting stump"),
		"Himp's next usual window rolls over at 10:00")
	world.minute = 13 * 60 + 59
	check(world.typical_schedule_hint(pip).contains("06:00–14:00"),
		"Pip's daytime browsing window holds through 13:59")
	world.minute = 14 * 60
	check(world.typical_schedule_hint(pip).contains("14:00–19:00")
		and world.typical_schedule_hint(pip).contains("lookout"),
		"Pip's lookout window begins at 14:00")
	world.minute = 16 * 60
	check(world.typical_schedule_hint(bramble).contains("16:00–19:00")
		and world.typical_schedule_hint(bramble).contains("western pines"),
		"Bramble's western pines window begins at 16:00")
	world.minute = 21 * 60
	check(world.typical_schedule_hint(himp).contains("21:00–06:00")
		and world.typical_schedule_hint(himp).contains("rests at the hut"),
		"Himp's night rest window begins at 21:00")
	world.minute = 5 * 60 + 59
	check(world.typical_schedule_hint(moss).contains("21:00–06:00"),
		"the overnight window wraps past midnight through 05:59")
	world.minute = 6 * 60
	check(world.typical_schedule_hint(moss).contains("06:00–10:00"),
		"the next usual window rolls over at 06:00")

	world.minute = 15 * 60
	var baseline: String = world.typical_schedule_hint(pip)
	pip.hunger = 10.0
	pip.intent = "fern"
	pip.until = -1
	pip.trail.clear()
	world.apply_thoughts({"pip": {"thought": "The fern trail looks inviting.", "action": "brook"}},
		{"pip": ["brook"]})
	check(not pip.trail.is_empty() or pip.intent == "brook",
		"model suggestion changes Pip's current route/activity for the invariance check")
	pip.hunger = 100.0
	world.foods.clover = 2
	check(world._can_do(pip, "graze"),
		"hunger priority can temporarily replace Pip's usual daytime activity")
	pip.trail.assign([GladeWorld.LANDMARKS.lookout])
	world.weather_cycle.weather_type = GladeWeatherCycle.WeatherType.DRIZZLE
	check(world.typical_schedule_hint(pip) == baseline,
		"hint ignores hunger, stocked forage, drizzle, interrupted route, and model suggestion")
	world.foods.clover = 0
	check(world.typical_schedule_hint(pip) == baseline,
		"hint stays the same when the shared forage stock is empty")
	world.minute = 22 * 60
	check(world._can_do(himp, "rest") and world.typical_schedule_hint(himp).contains("rests at the hut"),
		"night-rest priority matches Himp's usual overnight window")
	var unprofiled := GladeResident.new()
	unprofiled.id = "unprofiled"
	check(world.typical_schedule_hint(unprofiled).contains("no fixed activity window"),
		"unknown residents receive a clear schedule fallback")
	unprofiled.free()

	check(world.persist(), "save the world before checking derived schedule data")
	var save_before: Dictionary = world.journal.read("world")
	var saved_before := JSON.stringify(save_before)
	for actor: GladeResident in world.cast:
		world.typical_schedule_hint(actor)
	var save_after: Dictionary = world.journal.read("world")
	check(JSON.stringify(save_after) == saved_before and not save_after.has("schedule_hint"),
		"schedule hints do not mutate or add fields to save data")
	world.queue_free()
	await process_frame

	var viewport := SubViewport.new()
	viewport.size = Vector2i(1200, 760)
	root.add_child(viewport)
	var glade := GLADE.instantiate() as Control
	glade.settings_file.directory = directory
	viewport.add_child(glade)
	await process_frame
	await process_frame
	glade.world._interactive = false
	glade.portrait_buttons[0].pressed.emit()
	var schedule_tab := _tab_index(glade.resident_tabs, "Schedule")
	check(schedule_tab >= 0, "resident details retain a named Schedule tab")
	glade.resident_tabs.current_tab = schedule_tab
	check(glade.schedule_hint.text == glade.world.typical_schedule_hint(glade.world.cast[0])
		and glade.schedule_hint.text.contains("Usually "),
		"the Schedule tab displays the selected resident's derived hint")
	check(glade.schedule_caveat.text.contains("Needs, weather, routes, and suggestions")
		and glade.schedule_caveat.text.contains("change this plan"),
		"the card explains that world conditions can change a typical plan")
	for size: Vector2i in [Vector2i(1200, 760), Vector2i(1600, 900)]:
		viewport.size = size
		await process_frame
		await process_frame
		var panel_rect: Rect2 = glade.resident_panel.get_global_rect()
		var tab_rect: Rect2 = glade.schedule_scroll.get_global_rect()
		check(panel_rect.position.x >= 18.0 and panel_rect.end.x <= size.x - 18.0
			and panel_rect.position.y >= 18.0 and panel_rect.end.y <= size.y - 18.0,
			"resident schedule remains within the viewport at %s" % size)
		check(tab_rect.size.x > 0.0 and tab_rect.size.y > 0.0 and tab_rect.end.x <= panel_rect.end.x,
			"Schedule tab content is visible and bounded at %s" % size)
		var tab_bar: TabBar = glade.resident_tabs.get_tab_bar()
		var tab_shape: Rect2 = tab_bar.get_global_rect()
		var last_tab: Rect2 = tab_bar.get_tab_rect(schedule_tab)
		check(tab_shape.encloses(Rect2(tab_bar.global_position + last_tab.position, last_tab.size)),
			"the Schedule tab header fits its bar at %s" % size)
		for tab in glade.resident_tabs.get_tab_count():
			var tab_point: Vector2 = tab_bar.global_position + tab_bar.get_tab_rect(tab).get_center()
			_click_tab(viewport, tab_point)
			check(glade.resident_tabs.current_tab == tab
				and glade.resident_tabs.get_current_tab_control().visible,
				"mouse reaches %s at %s" % [tab_bar.get_tab_title(tab), size])
		glade.resident_tabs.current_tab = 0
		tab_bar.grab_focus()
		for _step in schedule_tab:
			_press_key(viewport, KEY_RIGHT)
		check(glade.resident_tabs.current_tab == schedule_tab and viewport.gui_get_focus_owner() == tab_bar,
			"keyboard navigation reaches Schedule at %s" % size)
		check(glade.schedule_hint.text == glade.world.typical_schedule_hint(glade.world.cast[glade.selected]),
			"the selected resident's Schedule card refreshes at %s" % size)
		glade.portrait_buttons[1].pressed.emit()
		check(glade.schedule_hint.text == glade.world.typical_schedule_hint(glade.world.cast[1]),
			"switching resident refreshes the schedule at %s" % size)
		glade.portrait_buttons[0].pressed.emit()
		await process_frame

	glade.queue_free()
	viewport.queue_free()
	await process_frame
	for path: String in DirAccess.get_files_at(directory):
		DirAccess.remove_absolute(directory.path_join(path))
	DirAccess.remove_absolute(directory)
	print("Resident schedule checks: %d failed" % failed)
	quit(1 if failed > 0 else 0)

func _tab_index(tabs: TabContainer, title: String) -> int:
	for index in tabs.get_tab_count():
		if tabs.get_tab_title(index) == title:
			return index
	return -1

func _press_key(viewport: Viewport, code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = true
	viewport.push_input(event, true)

func _click_tab(viewport: Viewport, point: Vector2) -> void:
	var event := InputEventMouseButton.new()
	event.position = point
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	viewport.push_input(event, true)
	event.pressed = false
	viewport.push_input(event, true)
	event.pressed = false
	viewport.push_input(event, true)

func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failed += 1
		push_error("FAIL " + label)
