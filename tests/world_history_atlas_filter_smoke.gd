extends SceneTree

const GLADE := preload("res://glade.tscn")
const JOURNAL := preload("res://scripts/journal.gd")
const WORLD := preload("res://scripts/world.gd")

var checks := 0
var failed := 0

func _initialize() -> void:
	await process_frame
	var directory := "user://world-history-filters-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var journal := JOURNAL.new()
	journal.directory = directory
	var history: Array[Dictionary] = [
		{"key": "visitor_acorn:placed", "kind": "visitor_acorn_placed", "day": 8,
			"resident_ids": [], "region": "Birch Grove", "subject_id": "visitor_acorn", "value": -1},
		{"key": "shared_path:complete:himp:pip:8", "kind": "shared_path_completion", "day": 8,
			"resident_ids": ["himp", "pip"], "region": "", "subject_id": "forest_path", "value": 3},
	]
	_check(journal.write("world", {"minute": 10 * WORLD.DAY, "visits": 1,
		"region_sightings": {"Glade": {"region": "Glade", "day": 9, "x": 160.0, "y": 120.0}},
		"world_history": history}), "write canonical atlas source fixture")
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1200, 760)
	root.add_child(viewport)
	var glade: Node = GLADE.instantiate()
	(glade.get("settings_file") as GladeJournal).directory = directory
	viewport.add_child(glade)
	await process_frame
	await process_frame
	glade.call("_set_journal_visible", true)
	(glade.get("journal_tabs") as TabContainer).current_tab = 1
	var list := glade.get("scrapbook_list") as VBoxContainer
	var region_filter := glade.get("scrapbook_region_filter") as OptionButton
	var category_filter := glade.get("scrapbook_category_filter") as OptionButton
	_check(list.get_child_count() == 3, "default filter selections show the stable complete atlas")
	category_filter.select(1)
	category_filter.item_selected.emit(1)
	_check(list.get_child_count() == 1 and _title(list, 0) == "Glade",
		"Places category keeps the canonical sighting row only")
	region_filter.select(1)
	region_filter.item_selected.emit(1)
	category_filter.select(0)
	category_filter.item_selected.emit(0)
	_check(list.get_child_count() == 1 and _title(list, 0) == "An acorn was left by the visitor",
		"region filter selects the matching visitor history while preserving chronology")
	category_filter.select(2)
	category_filter.item_selected.emit(2)
	_check(list.get_child_count() == 0
		and (glade.get("scrapbook_empty") as Label).visible
		and (glade.get("scrapbook_empty") as Label).text.contains("No scrapbook entries"),
		"a valid region/category combination with no rows shows filtered empty feedback")
	var escape := InputEventKey.new()
	escape.keycode = KEY_ESCAPE
	escape.pressed = true
	glade.call("_unhandled_key_input", escape)
	_check(region_filter.selected == 0 and category_filter.selected == 0
		and list.get_child_count() == 3 and (glade.get("journal_panel") as Control).visible,
		"Escape resets both filters without closing the Journal")
	var panel := glade.get("journal_panel") as Control
	var bounds := Rect2(Vector2.ZERO, Vector2(viewport.size))
	_check(bounds.encloses(panel.get_global_rect()), "filter controls keep the Scrapbook inside the 1200x760 layout")
	_check((glade.get("scrapbook_reset_filters") as Button).focus_mode != Control.FOCUS_NONE,
		"the visible Reset control is keyboard focusable")
	glade.queue_free()
	await process_frame
	viewport.queue_free()
	await process_frame
	print("World history atlas filter smoke: %d passed, %d failed" % [checks - failed, failed])
	quit(1 if failed > 0 else 0)

func _title(list: VBoxContainer, index: int) -> String:
	var card := list.get_child(index) as Control
	return ((card.get_child(0) as VBoxContainer).get_child(0) as Label).text

func _check(condition: bool, label: String) -> void:
	checks += 1
	if condition:
		print("PASS ", label)
	else:
		failed += 1
		push_error("FAIL " + label)
