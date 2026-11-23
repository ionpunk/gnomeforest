extends SceneTree

const GLADE := preload("res://glade.tscn")
const GOLD := Color("#d6ae70")
const FOCUS_CREAM := Color("#f4e8c9")

var failed := 0

func _initialize() -> void:
	await process_frame
	var directory := "user://resident-tabs-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1200, 760)
	root.add_child(viewport)
	var glade := GLADE.instantiate() as Control
	glade.settings_file.directory = directory
	viewport.add_child(glade)
	await process_frame
	glade.world._interactive = false
	glade.portrait_buttons[0].pressed.emit()
	await process_frame

	var resident_tabs := glade.get("resident_tabs") as TabContainer
	var tab_bar: TabBar = resident_tabs.get_tab_bar()
	var selected_style := tab_bar.get_theme_stylebox("tab_selected") as StyleBoxFlat
	var idle_style := tab_bar.get_theme_stylebox("tab_unselected") as StyleBoxFlat
	var focus_style := tab_bar.get_theme_stylebox("tab_focus") as StyleBoxFlat
	check(selected_style != null and idle_style != null and focus_style != null,
		"resident tab styles define idle, selected, and focus states")
	if selected_style != null and idle_style != null and focus_style != null:
		check(selected_style.bg_color.get_luminance() > idle_style.bg_color.get_luminance(),
			"selected tab has a brighter fill than idle tabs")
		check(selected_style.border_color == GOLD and selected_style.border_width_bottom >= 3
			and selected_style.corner_radius_top_left > selected_style.corner_radius_bottom_left,
			"selected tab has a gold lower marker and a distinct rounded-top shape")
		check(focus_style.border_color == FOCUS_CREAM and focus_style.border_width_left >= 2
			and focus_style.corner_radius_top_left == focus_style.corner_radius_top_right,
			"keyboard focus uses a clear cream outline with a consistent shape")
	check(tab_bar.focus_mode == Control.FOCUS_ALL and viewport.gui_get_focus_owner() == tab_bar,
		"opening resident details places keyboard focus on the tab bar")

	for size in [Vector2i(1200, 760), Vector2i(1600, 900)]:
		viewport.size = size
		await process_frame
		await process_frame
		_check_tab_layout(glade, Vector2(size))
		resident_tabs.current_tab = 0
		tab_bar.grab_focus()
		_press_key(viewport, KEY_RIGHT)
		check(resident_tabs.current_tab == 1 and viewport.gui_get_focus_owner() == tab_bar,
			"keyboard selects Attributes and keeps focus visible at %s" % size)
		_press_key(viewport, KEY_ESCAPE)
		check(not glade.resident_panel.visible and glade.portrait_buttons[0].has_focus(),
			"Escape closes resident details and restores portrait focus at %s" % size)
		glade.portrait_buttons[0].pressed.emit()
		tab_bar = resident_tabs.get_tab_bar()

	glade.free()
	viewport.free()
	for path in DirAccess.get_files_at(directory):
		DirAccess.remove_absolute(directory.path_join(path))
	DirAccess.remove_absolute(directory)
	print("Resident tab checks: %d failed" % failed)
	quit(1 if failed > 0 else 0)

func _check_tab_layout(glade: Control, viewport_size: Vector2) -> void:
	var resident_tabs := glade.get("resident_tabs") as TabContainer
	var tab_bar: TabBar = resident_tabs.get_tab_bar()
	var tab_bar_rect: Rect2 = tab_bar.get_global_rect()
	var panel_rect: Rect2 = glade.resident_panel.get_global_rect()
	check(panel_rect.position.x >= 18.0 and panel_rect.end.x <= viewport_size.x - 18.0
		and panel_rect.position.y >= 18.0 and panel_rect.end.y <= viewport_size.y - 18.0,
		"resident tabs remain within the supported viewport at %s" % viewport_size)
	for index in resident_tabs.get_tab_count():
		var tab_rect: Rect2 = tab_bar.get_tab_rect(index)
		check(tab_bar_rect.encloses(Rect2(tab_bar.global_position + tab_rect.position, tab_rect.size)),
			"tab %d shape stays within the tab bar at %s" % [index, viewport_size])

func _press_key(viewport: Viewport, code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = true
	viewport.push_input(event, true)
	event.pressed = false
	viewport.push_input(event, true)

func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failed += 1
		push_error("FAIL " + label)
