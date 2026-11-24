extends SceneTree

const GLADE := preload("res://glade.tscn")
const JOURNAL := preload("res://scripts/journal.gd")
const WORLD := preload("res://scripts/world.gd")

var passed := 0
var failed := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var directory := "user://region-scrapbook-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var records := {
		"Moonlit Clearing": _record("Moonlit Clearing", 2),
		"Birch grove": _record("Birch grove", 4),
		"Glade": _record("Glade", 4),
		"Deep forest": _record("Deep forest", 1),
		"Mushroom Hollow": _record("Mushroom Hollow", 0),
		"Berry Thicket": _record("Berry Thicket", 3),
		"Rocky Ridge": _record("Rocky Ridge", 5),
		"Flower opening": _record("Flower opening", 2),
		"Fern marsh": _record("Fern marsh", 3),
		"Pond": _record("Pond", 5),
		"Fernlight Grove": _record("Fernlight Grove", 5),
	}
	var journal := JOURNAL.new()
	journal.directory = directory
	_check(journal.write("world", {"minute": 5 * WORLD.DAY + 200, "visits": 1,
		"region_sightings": records}), "seed a save with first-sighting records")
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1200, 760)
	root.add_child(viewport)
	var glade := GLADE.instantiate()
	glade.settings_file.directory = directory
	viewport.add_child(glade)
	await process_frame
	await process_frame
	glade._set_journal_visible(true)
	glade.journal_tabs.current_tab = 1
	await process_frame
	_check(glade.journal_tabs.get_tab_title(0) == "Chronicle"
		and glade.journal_tabs.get_tab_title(1) == "Scrapbook",
		"Scrapbook is a separate tab beside the existing Chronicle")
	_check(glade.log_list.get_child_count() > 0 and glade.recent != null,
		"the Chronicle and letter preview remain available")
	var names := _displayed_regions(glade.scrapbook_list)
	_check(names == ["Fernlight Grove", "Pond", "Rocky Ridge", "Birch grove", "Glade", "Berry Thicket",
		"Fern marsh", "Flower opening", "Moonlit Clearing", "Deep forest", "Mushroom Hollow"],
		"saved sightings render newest first and alphabetically for same-day ties")
	_check(glade.scrapbook_list.get_child(0).get_child(0).get_child(1).text == "First sighting · Day 6",
		"cards show the saved glade day")
	var first_order := names.duplicate()
	glade._refresh_scrapbook()
	_check(_displayed_regions(glade.scrapbook_list) == first_order,
		"refreshing preserves deterministic sighting order")
	_check(_all_entries_focusable(glade.scrapbook_entry_buttons),
		"scrapbook entries expose keyboard-focusable map-navigation controls")
	glade.world.region_sightings.clear()
	glade._refresh_scrapbook()
	_check(glade.scrapbook_empty.visible and glade.scrapbook_list.get_child_count() == 0,
		"a save with no sightings shows the gentle empty state")
	glade.world.region_sightings = records.duplicate(true)
	glade.last_scrapbook_render = ""
	glade._refresh_scrapbook()
	for size: Vector2i in [Vector2i(1200, 760), Vector2i(1600, 900)]:
		viewport.size = size
		await process_frame
		await process_frame
		var safe_area := Rect2(Vector2(18, 18), Vector2(size) - Vector2(36, 36))
		_check(safe_area.encloses(glade.journal_panel.get_global_rect()),
			"Scrapbook panel stays inside the %dx%d safe area" % [size.x, size.y])
		_check(glade.scrapbook_scroll.size.x > 0 and glade.scrapbook_scroll.size.y > 0,
			"Scrapbook content receives usable space at %dx%d" % [size.x, size.y])
	var scrollbar: VScrollBar = glade.scrapbook_scroll.get_v_scroll_bar()
	var can_scroll := scrollbar.visible and scrollbar.max_value > scrollbar.page
	var last_card := glade.scrapbook_list.get_child(glade.scrapbook_list.get_child_count() - 1) as Control
	var last_card_fits: bool = last_card.get_global_rect().end.y <= glade.scrapbook_scroll.get_global_rect().end.y + 1.0
	_check(can_scroll or last_card_fits,
		"the full regional collection fits at once or remains reachable by scrolling")
	glade.queue_free()
	await process_frame
	viewport.queue_free()
	await process_frame
	for file_name in DirAccess.get_files_at(directory):
		DirAccess.remove_absolute(directory.path_join(file_name))
	DirAccess.remove_absolute(directory)
	print("Region scrapbook smoke: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)

func _record(region: String, day: int) -> Dictionary:
	return {"region": region, "day": day, "x": 100.0, "y": 200.0}

func _displayed_regions(list: VBoxContainer) -> Array[String]:
	var names: Array[String] = []
	for card in list.get_children():
		var content := card.get_child(0) as VBoxContainer
		names.append((content.get_child(0) as Label).text)
	return names

func _all_entries_focusable(buttons: Array[Button]) -> bool:
	if buttons.is_empty():
		return false
	for button: Button in buttons:
		if button.focus_mode != Control.FOCUS_ALL or button.tooltip_text.is_empty():
			return false
	return true

func _check(condition: bool, label: String) -> void:
	if condition:
		passed += 1
		print("PASS ", label)
	else:
		failed += 1
		push_error("FAIL " + label)
