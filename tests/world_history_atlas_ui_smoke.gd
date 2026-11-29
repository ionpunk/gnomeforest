extends SceneTree

const GLADE := preload("res://glade.tscn")
const JOURNAL := preload("res://scripts/journal.gd")
const WORLD := preload("res://scripts/world.gd")
const PRIVATE_NOTE := "private letter body never belongs in the atlas"

var checks := 0
var failed := 0

func _initialize() -> void:
	await process_frame
	var directory := "user://world-history-atlas-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var journal := JOURNAL.new()
	journal.directory = directory
	var sighting := {"Glade": {"region": "Glade", "day": 9, "x": 160.0, "y": 120.0}}
	var history: Array[Dictionary] = [
		{"key": "visitor_acorn:placed", "kind": "visitor_acorn_placed", "day": 8,
			"resident_ids": [], "region": "Birch Grove", "subject_id": "visitor_acorn", "value": -1},
		{"key": "shared_path:complete:marigold:pip:8", "kind": "shared_path_completion", "day": 8,
			"resident_ids": ["marigold", "pip"], "region": "", "subject_id": "forest_path", "value": 3},
		{"key": "garden_seed_sort:marigold:9:0", "kind": "garden_seed_sorting", "day": 8,
			"resident_ids": ["marigold"], "region": "Glade", "subject_id": "carrot", "value": 1},
		{"key": "visitor_acorn:moved:1", "kind": "visitor_acorn_moved", "day": 8,
			"resident_ids": [], "region": "Birch Grove", "subject_id": "visitor_acorn_10_12", "value": -1},
		{"key": "visitor_note:8:1", "kind": "visitor_note_submission", "day": 8,
			"resident_ids": [], "region": "", "subject_id": "letter_post", "value": -1},
	]
	_check(journal.write("world", {"minute": 10 * WORLD.DAY, "visits": 1,
		"region_sightings": sighting, "world_history": history,
		"notes": [{"text": PRIVATE_NOTE, "minute": 9 * WORLD.DAY, "read": false}]}),
		"history atlas fixture writes existing canonical save fields")
	var glade: Node = GLADE.instantiate()
	(glade.get("settings_file") as GladeJournal).directory = directory
	root.add_child(glade)
	await process_frame
	await process_frame
	glade.call("_set_journal_visible", true)
	glade.journal_tabs.current_tab = 1
	glade.call("_refresh_scrapbook")
	var list: VBoxContainer = glade.get("scrapbook_list") as VBoxContainer
	_check(list.get_child_count() == 6,
		"Scrapbook renders canonical region discovery alongside saved history records")
	_check(_title(list, 0) == "Glade" and _date(list, 0) == "First sighting · Day 10",
		"newest region discovery appears first with its original day label")
	_check(_title(list, 1) == "Carrot seeds sorted for garden bed 1"
		and _date(list, 1) == "Glade day 9" and _source(list, 1).contains("Marigold")
		and _detail(list, 1).contains("Carrot seed packet")
		and _detail(list, 1).contains("Bed 1"),
		"seed sorting appears as a factual, resident-sourced garden milestone")
	_check(_title(list, 2) == "Shared Path Project completed"
		and _date(list, 2) == "Glade day 9",
		"same-day history sorts stably by key and names the factual milestone")
	_check(_source(list, 2).contains("Marigold") and _source(list, 2).contains("Fluffy"),
		"resident source metadata is rendered from canonical participant IDs")
	_check(_title(list, 3) == "The visitor moved the acorn"
		and _source(list, 3).contains("Visitor") and _source(list, 3).contains("Birch Grove"),
		"same-day visitor move sorts by its canonical source key and keeps provenance")
	_check(_title(list, 4) == "An acorn was left by the visitor"
		and _source(list, 4).contains("Visitor") and _source(list, 4).contains("Birch Grove"),
		"same-day acorn placement follows the stable key order and names its region")
	_check(_title(list, 5) == "A note was left at the letter post"
		and _source(list, 5).contains("Letter post")
		and _detail(list, 5).contains("Submission metadata only")
		and _detail(list, 5).contains("Letter text stays private"),
		"note provenance and privacy-safe submission detail use saved metadata only")
	_check(glade.get("scrapbook_entry_buttons").size() == 1,
		"only canonical region sightings retain map-navigation controls")
	var focus_buttons: Array[Button] = glade.get("scrapbook_focus_buttons")
	_check(focus_buttons.size() == list.get_child_count()
		and _all_scrapbook_rows_keyboard_navigable(focus_buttons),
		"every history and sighting row is focusable with chronological up/down neighbors")
	if focus_buttons.size() == list.get_child_count() and not focus_buttons.is_empty():
		focus_buttons[2].grab_focus()
		await process_frame
		_check(focus_buttons[2].has_focus(), "keyboard focus can land on a non-sighting history row")
		var down := InputEventKey.new()
		down.keycode = KEY_DOWN
		down.physical_keycode = KEY_DOWN
		down.pressed = true
		Input.parse_input_event(down)
		await process_frame
		_check(focus_buttons[3].has_focus(), "Down moves keyboard focus to the next chronological row")
	glade.call("_refresh_scrapbook")
	_check(list.get_child_count() == 6, "repeated refresh does not duplicate history rows")
	var rendered_text := _rendered_text(list)
	_check(not rendered_text.contains(PRIVATE_NOTE),
		"private note body is excluded from every atlas label")
	var world: GladeWorld = glade.get("world") as GladeWorld
	_check(world.world_history_ledger.records == history,
		"Scrapbook detail rendering leaves canonical saved history records unchanged")
	world.region_sightings.clear()
	world.world_history_ledger.records.clear()
	glade.call("_refresh_scrapbook")
	var empty_label := glade.get("scrapbook_empty") as Label
	_check(empty_label.visible
		and list.get_child_count() == 0, "empty canonical sources show the existing gentle empty state")
	glade.queue_free()
	await process_frame
	print("World history atlas UI smoke: %d passed, %d failed" % [checks - failed, failed])
	quit(1 if failed > 0 else 0)

func _title(list: VBoxContainer, index: int) -> String:
	var card := list.get_child(index) as Control
	var content := card.get_child(0) as VBoxContainer
	return (content.get_child(0) as Label).text

func _date(list: VBoxContainer, index: int) -> String:
	var content := list.get_child(index).get_child(0) as VBoxContainer
	return (content.get_child(1) as Label).text

func _source(list: VBoxContainer, index: int) -> String:
	var content := list.get_child(index).get_child(0) as VBoxContainer
	return (content.get_child(2) as Label).text

func _detail(list: VBoxContainer, index: int) -> String:
	var content := list.get_child(index).get_child(0) as VBoxContainer
	return (content.get_child(3) as Label).text

func _all_scrapbook_rows_keyboard_navigable(buttons: Array[Button]) -> bool:
	if buttons.is_empty():
		return false
	for index in buttons.size():
		var button := buttons[index]
		var previous_index := posmod(index - 1, buttons.size())
		var next_index := posmod(index + 1, buttons.size())
		if button.focus_mode != Control.FOCUS_ALL or button.tooltip_text.is_empty() \
				or button.focus_neighbor_top != button.get_path_to(buttons[previous_index]) \
				or button.focus_neighbor_bottom != button.get_path_to(buttons[next_index]):
			return false
	return true

func _rendered_text(control: Control) -> String:
	var result := ""
	if control is Label:
		result += (control as Label).text + " "
	for child: Node in control.get_children():
		if child is Control:
			result += _rendered_text(child as Control)
	return result

func _check(condition: bool, label: String) -> void:
	checks += 1
	if condition:
		print("PASS ", label)
	else:
		failed += 1
		push_error("FAIL " + label)
