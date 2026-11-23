extends SceneTree

const GLADE := preload("res://glade.tscn")

var failed := 0

func _initialize() -> void:
	await process_frame
	var directory := "user://thought-layout-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var viewport := _make_viewport(Vector2i(1200, 760))
	var glade := _make_glade(viewport, directory)
	await process_frame
	glade.world._interactive = false
	var resident: GladeResident = glade.world.cast[0]
	var current := "The quiet morning carries every small sound from the brook. ".repeat(8)
	var history: Array[String] = [current]
	for index in 5:
		history.append(("Earlier thought %d: a silver moth drifted between the fern leaves and over the pond. " % index).repeat(4))
	resident.restore_thought(current, history)
	glade._refresh()
	check(glade.world.persist(), "save a long thought and its recent history")
	glade.portrait_buttons[0].pressed.emit()
	glade.resident_tabs.current_tab = 1
	await process_frame

	for size in [Vector2i(1200, 760), Vector2i(1600, 900)]:
		viewport.size = size
		await process_frame
		await process_frame
		_check_thought_layout(glade, Vector2(size))

	var scrollbar: VScrollBar = glade.thought_scroll.get_v_scroll_bar()
	glade.resident_tabs.current_tab = 0
	glade.resident_tabs.get_tab_bar().grab_focus()
	_press_key(viewport, KEY_RIGHT)
	check(glade.resident_tabs.current_tab == 1,
		"keyboard tab navigation opens Thoughts without changing its text layout")
	check(scrollbar.visible and scrollbar.max_value > scrollbar.page,
		"long current and saved history remain scrollable")
	var down := InputEventAction.new()
	down.action = &"ui_down"
	down.pressed = true
	var before_scroll := scrollbar.value
	glade._scroll_history(down, scrollbar)
	check(scrollbar.value > before_scroll, "keyboard scrolling advances through earlier thoughts")
	var pip: GladeResident = glade.world.cast[1]
	check(pip.thought != resident.thought, "fixture gives residents distinct thoughts")
	glade.portrait_buttons[1].pressed.emit()
	var pip_display := "“%s”" % pip.thought if not pip.thought.is_empty() else "No model thought yet."
	check(glade.selected == 1 and glade.thought.text == pip_display
		and glade.thought_scroll.scroll_vertical == 0,
		"resident selection restores the selected thought at the top of its history")
	glade.portrait_buttons[0].pressed.emit()
	check(glade.thought.text == "“%s”" % current
		and glade.thought_history_label.text.contains("Earlier thought 0"),
		"saved thought text and history remain readable after switching residents")

	var reopened_viewport := _make_viewport(Vector2i(1200, 760))
	var reopened := _make_glade(reopened_viewport, directory)
	await process_frame
	await process_frame
	check(reopened.world.cast[0].thought == current and reopened.world.cast[0].thought_history == history,
		"thought history survives a save and reopen unchanged")
	reopened.portrait_buttons[0].pressed.emit()
	reopened.resident_tabs.current_tab = 1
	await process_frame
	_check_thought_layout(reopened, Vector2(1200, 760))

	glade.free()
	viewport.free()
	reopened.free()
	reopened_viewport.free()
	for path in DirAccess.get_files_at(directory):
		DirAccess.remove_absolute(directory.path_join(path))
	DirAccess.remove_absolute(directory)
	print("Thought layout checks: %d failed" % failed)
	quit(1 if failed > 0 else 0)

func _make_viewport(size: Vector2i) -> SubViewport:
	var viewport := SubViewport.new()
	viewport.size = size
	root.add_child(viewport)
	return viewport

func _make_glade(viewport: SubViewport, directory: String) -> Control:
	var glade := GLADE.instantiate() as Control
	glade.settings_file.directory = directory
	viewport.add_child(glade)
	return glade

func _check_thought_layout(glade: Control, viewport_size: Vector2) -> void:
	var scroll := glade.get("thought_scroll") as ScrollContainer
	var thought := glade.get("thought") as Label
	var history := glade.get("thought_history_label") as Label
	var panel := glade.get("resident_panel") as Control
	var scroll_rect: Rect2 = scroll.get_global_rect()
	var thought_rect: Rect2 = thought.get_global_rect()
	var history_rect: Rect2 = history.get_global_rect()
	var gap: float = history_rect.position.y - thought_rect.end.y
	check(thought_rect.position.x >= scroll_rect.position.x - 1.0
		and thought_rect.end.x <= scroll_rect.end.x + 1.0
		and history_rect.position.x >= scroll_rect.position.x - 1.0
		and history_rect.end.x <= scroll_rect.end.x + 1.0,
		"thought and history wrap inside the scroll width at %s" % viewport_size)
	check(thought_rect.end.y <= history_rect.position.y + 1.0 and gap >= -1.0 and gap <= 18.0,
		"current thought and history are stacked without overlap or excessive space at %s" % viewport_size)
	check(thought.get_line_count() > 1 and scroll_rect.size.x > 200.0,
		"a long current thought wraps across the usable panel at %s" % viewport_size)
	check(Rect2(Vector2(18, 18), viewport_size - Vector2(36, 36)).grow(1).encloses(panel.get_global_rect()),
		"the resident panel stays within the safe area at %s" % viewport_size)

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
