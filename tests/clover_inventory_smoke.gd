extends SceneTree

const WORLD := preload("res://scripts/world.gd")

var failed := 0

func _initialize() -> void:
	await process_frame
	var directory := "user://clover-inventory-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var world: GladeWorld = WORLD.new()
	root.add_child(world)
	world.open_world(directory, false)
	var pip: GladeResident = world.cast[1]
	pip.spot = GladeWorld.LANDMARKS.clover
	pip.intent = "graze"
	world.foods.clover = 4
	world._arrive(pip)
	check(world.foods.clover == 2 and world.has_pocket_clover_sprig,
		"Pip eats one clover and pockets one sprig with one extra shared-stock decrement")
	pip.hunger = 60.0
	pip.intent = "graze"
	world.foods.clover = 2
	world._arrive(pip)
	check(world.foods.clover == 0 and world.inventory_count("pip", "clover_sprig") == 2,
		"a second graze fills the two-item clover stack")
	check(world.persist(), "save Pip's clover sprig")
	world.free()

	var reopened: GladeWorld = WORLD.new()
	root.add_child(reopened)
	reopened.open_world(directory, false)
	var pip_again: GladeResident = reopened.cast[1]
	check(reopened.has_pocket_clover_sprig
		and reopened.inventory_count("pip", "clover_sprig") == 2,
		"Pip's stacked sprigs survive reopening")
	pip_again.hunger = 55.0
	check(reopened._routine(pip_again) == "eat_clover_sprig",
		"a hungry Pip chooses the saved sprig before shared forage")
	var stock_before: int = int(reopened.foods.clover)
	pip_again.intent = "eat_clover_sprig"
	reopened._arrive(pip_again)
	check(reopened.inventory_count("pip", "clover_sprig") == 1
		and reopened.foods.clover == stock_before
		and pip_again.hunger < 55.0,
		"eating one saved sprig feeds Pip without consuming shared clover")
	check(reopened.persist(), "save the consumed pocket state")
	reopened.free()

	var legacy_journal := GladeJournal.new()
	legacy_journal.directory = directory
	var old_save: Dictionary = legacy_journal.read("world")
	old_save.erase("has_pocket_clover_sprig")
	old_save.erase("resident_inventory")
	old_save.saved_at = Time.get_unix_time_from_system() + 1.0
	check(legacy_journal.write("world", old_save), "write a legacy save without the sprig field")
	var legacy: GladeWorld = WORLD.new()
	root.add_child(legacy)
	legacy.open_world(directory, false)
	check(not legacy.has_pocket_clover_sprig, "legacy saves default Pip's inventory to empty")
	legacy.free()
	var scene: PackedScene = load("res://glade.tscn") as PackedScene
	var ui: Node = scene.instantiate()
	var settings: GladeJournal = ui.get("settings_file") as GladeJournal
	settings.directory = directory
	var original_size: Vector2i = root.size
	root.add_child(ui)
	await process_frame
	ui.call("_open_resident", 1)
	var ui_world: GladeWorld = ui.get("world") as GladeWorld
	var ui_item: Label = ui.get("inventory_item") as Label
	var ui_tabs: TabContainer = ui.get("resident_tabs") as TabContainer
	var inventory_tab := -1
	for index in ui_tabs.get_tab_count():
		if ui_tabs.get_tab_title(index) == "Inventory":
			inventory_tab = index
			break
	ui_tabs.current_tab = inventory_tab
	for size: Vector2i in [Vector2i(1200, 760), Vector2i(1600, 900)]:
		root.size = size
		ui_world.has_pocket_clover_sprig = false
		ui_world.changed.emit()
		await process_frame
		await process_frame
		check(ui_item.text.contains("Slots used: 0 / 2")
			and ui_item.text.contains("Nothing carried."),
			"Inventory shows Pip's legacy empty pocket at %s" % size)
		ui_world.has_pocket_clover_sprig = true
		ui_world.changed.emit()
		await process_frame
		var panel_rect: Rect2 = (ui_tabs.get_tab_control(inventory_tab) as Control).get_global_rect()
		var item_rect: Rect2 = ui_item.get_global_rect()
		check(ui_item.text.contains("Clover sprig   ×1 / 2")
			and ui_item.text.contains("Use: ") and ui_item.is_visible_in_tree(),
			"Inventory shows Pip's item, quantity, and use rule at %s" % size)
		check(item_rect.size.x <= panel_rect.size.x + 1.0
			and ui_item.autowrap_mode == TextServer.AUTOWRAP_WORD_SMART,
			"clover sprig label wraps inside the Inventory panel at %s" % size)
	ui.queue_free()
	await process_frame
	root.size = original_size
	for path in DirAccess.get_files_at(directory):
		DirAccess.remove_absolute(directory.path_join(path))
	DirAccess.remove_absolute(directory)
	print("Clover inventory checks: %d failed" % failed)
	quit(1 if failed > 0 else 0)

func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failed += 1
		push_error("FAIL " + label)
