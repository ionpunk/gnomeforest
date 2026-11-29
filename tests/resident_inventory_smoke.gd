extends SceneTree

const WORLD := preload("res://scripts/world.gd")
const BRAIN := preload("res://scripts/brain.gd")
const GLADE_SCENE := preload("res://glade.tscn")

var failed := 0

func _initialize() -> void:
	await process_frame
	var directory := "user://resident-inventory-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var world: GladeWorld = WORLD.new()
	root.add_child(world)
	world.open_world(directory, false)
	var himp: GladeResident = world.cast[0]
	var pip: GladeResident = world.cast[1]

	himp.spot = GladeWorld.LANDMARKS.berries
	himp.intent = "forage"
	world.foods.berries = 3
	world._arrive(himp)
	check(world.inventory_count("himp", "packed_berry") == 1
		and world.foods.berries == 1,
		"Himp acquires one packed berry only when two patch berries remain after eating")
	world._refresh_decor()
	check(world.terrain.state_tiles.get_cell_atlas_coords(Vector2i(8, 6)) == Vector2i(3, 7)
		and world.terrain.state_tiles.get_cell_source_id(Vector2i(9, 6)) < 0,
		"the berry patch cue follows the remaining shared stock after eating and packing")
	check(world.inventory_slot_count("himp") == 1
		and world.can_add_inventory_item("himp", "packed_berry"),
		"a stack occupies one inventory slot")
	check(world.try_add_inventory_item("himp", "packed_berry")
		and world.inventory_count("himp", "packed_berry") == 2,
		"packed berries stack to their defined maximum")
	check(not world.try_add_inventory_item("himp", "packed_berry")
		and not world.try_add_inventory_item("himp", "unknown_item"),
		"inventory rejects over-capacity stacks and unregistered items")
	check(world.try_add_inventory_item("himp", "clover_sprig")
		and world.inventory_slot_count("himp") == GladeWorld.INVENTORY_SLOT_LIMIT,
		"a different item consumes a separate slot")

	pip.spot = GladeWorld.LANDMARKS.clover
	pip.position = pip.spot
	pip.intent = "graze"
	world.foods.clover = 4
	world._arrive(pip)
	check(world.foods.clover == 2 and world.inventory_count("pip", "clover_sprig") == 1,
		"Pip eats one clover and acquires one additional sprig")
	world._refresh_decor()
	check(world.terrain.state_tiles.get_cell_atlas_coords(Vector2i(3, 6)) == Vector2i(8, 7),
		"the clover patch cue follows the remaining shared stock after eating and packing")
	check(world.try_add_inventory_item("pip", "clover_sprig")
		and world.inventory_count("pip", "clover_sprig") == 2
		and not world.try_add_inventory_item("pip", "clover_sprig"),
		"clover sprigs stack up to their explicit capacity")

	pip.hunger = 55.0
	pip.intent = "brook"
	pip.trail.clear()
	pip.until = world.minute - 1
	var perception := world.perception(false)
	var pip_context: Dictionary = {}
	for entry: Dictionary in perception:
		if entry.get("id", "") == "pip":
			pip_context = entry
			break
	var inventory: Dictionary = pip_context.get("inventory", {})
	var held_items: Array = inventory.get("items", [])
	var sprig: Dictionary = held_items[0] if not held_items.is_empty() else {}
	check(inventory.get("slots_used", 0) == 1 and inventory.get("slot_capacity", 0) == 2
		and sprig.get("id", "") == "clover_sprig"
		and sprig.get("name", "") == "Clover sprig"
		and sprig.get("quantity", 0) == 2
		and not str(sprig.get("use", "")).is_empty(),
		"inference context describes held item names, quantities, and use rules")
	var brain: GladeBrain = BRAIN.new()
	var prompt: Array[Dictionary] = brain._prompt_context(perception, 1)
	var prompt_inventory: Dictionary = {}
	for resident: Dictionary in prompt:
		if resident.get("id", "") == "pip":
			var world_context: Dictionary = resident.get("world_context", {})
			prompt_inventory = world_context.get("inventory", {})
			break
	brain.free()
	check(prompt_inventory == inventory,
		"the inference prompt carries the validated inventory context")

	var offered_actions: Array = pip_context.get("offered_actions", [])
	check(offered_actions.has("eat_clover_sprig"),
		"a hungry Pip is offered the use action while carrying a sprig")
	world.apply_thoughts({"pip": {
		"thought": "I can eat one of my saved sprigs.",
		"action": "eat_clover_sprig"
	}}, {"pip": offered_actions}, {"pip": pip_context})
	check(pip.intent == "eat_clover_sprig",
		"the simulation accepts an offered, currently valid item-use proposal")
	pip.spot = GladeWorld.LANDMARKS.clover
	pip.position = pip.spot
	pip.trail.clear()
	world._arrive(pip)
	check(world.inventory_count("pip", "clover_sprig") == 1 and pip.hunger == 0.0,
		"using a stacked sprig consumes exactly one and feeds Pip")

	pip.hunger = 55.0
	pip.intent = "brook"
	pip.trail.clear()
	pip.until = world.minute - 1
	var inventory_request: Dictionary = {}
	for entry: Dictionary in world.perception(false):
		if entry.get("id", "") == "pip":
			inventory_request = entry
			break
	var request_actions: Array = inventory_request.get("offered_actions", [])
	world.try_remove_inventory_item("pip", "clover_sprig", 1)
	world.apply_thoughts({"pip": {
		"thought": "I will eat the sprig I had.",
		"action": "eat_clover_sprig"
	}}, {"pip": request_actions}, {"pip": inventory_request})
	# The thought text may still be shown; only the item-use action must be refused.
	check(pip.intent == "brook"
		and world.inventory_count("pip", "clover_sprig") == 0,
		"an in-flight use proposal is rejected after its inventory snapshot changes")
	world.try_add_inventory_item("pip", "clover_sprig")
	pip.hunger = 30.0
	pip.until = world.minute - 1
	world.apply_thoughts({"pip": {
		"thought": "I will use a clover sprig now.",
		"action": "eat_clover_sprig"
	}}, {"pip": ["eat_clover_sprig"]})
	check(pip.intent == "brook" and world.inventory_count("pip", "clover_sprig") == 1,
		"a stale item-use proposal is rejected when Pip is not hungry enough")
	pip.intent = "eat_clover_sprig"
	var hunger_before_invalid_use := pip.hunger
	world._arrive(pip)
	check(world.inventory_count("pip", "clover_sprig") == 1
		and pip.hunger == hunger_before_invalid_use,
		"arrival revalidates item use instead of consuming it after state changes")
	pip.hunger = 55.0
	world.try_remove_inventory_item("pip", "clover_sprig", 1)
	pip.intent = "brook"
	pip.until = world.minute - 1
	world.apply_thoughts({"pip": {
		"thought": "I will eat the sprig I had.",
		"action": "eat_clover_sprig"
	}}, {"pip": ["eat_clover_sprig"]})
	check(pip.intent == "brook",
		"the simulation rejects a model-proposed use when the item is gone")

	check(world.persist(), "save the resident inventory")
	var saved: Dictionary = world.journal.read("world")
	var saved_inventory: Dictionary = saved.get("resident_inventory", {})
	check(saved_inventory.get("himp", {}).get("packed_berry", 0) == 2
		and saved_inventory.get("himp", {}).get("clover_sprig", 0) == 1,
		"save data stores item identifiers and integer quantities")
	world.free()

	var reopened: GladeWorld = WORLD.new()
	root.add_child(reopened)
	reopened.open_world(directory, false)
	check(reopened.inventory_count("himp", "packed_berry") == 2
		and reopened.inventory_count("himp", "clover_sprig") == 1
		and reopened.inventory_count("pip", "clover_sprig") == 0,
		"new-format inventories survive save and reopen")
	var legacy_journal := GladeJournal.new()
	legacy_journal.directory = directory
	var legacy_save: Dictionary = legacy_journal.read("world")
	legacy_save.erase("resident_inventory")
	legacy_save["has_pocket_berry"] = true
	legacy_save["has_pocket_clover_sprig"] = true
	legacy_save["saved_at"] = Time.get_unix_time_from_system() + 1.0
	check(legacy_journal.write("world", legacy_save),
		"write a legacy save with the original pocket-item flags")
	reopened.free()

	var legacy: GladeWorld = WORLD.new()
	root.add_child(legacy)
	legacy.open_world(directory, false)
	check(legacy.inventory_count("himp", "packed_berry") == 1
		and legacy.inventory_count("pip", "clover_sprig") == 1,
		"legacy pocket-item flags migrate into one-item inventory stacks")
	legacy.free()

	var ui_directory := directory + "-ui"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(ui_directory))
	var saved_window_size: Vector2i = root.size
	var ui: Node = GLADE_SCENE.instantiate()
	var settings: GladeJournal = ui.get("settings_file") as GladeJournal
	settings.directory = ui_directory
	root.add_child(ui)
	await process_frame
	var ui_world: GladeWorld = ui.get("world") as GladeWorld
	var inventory_label: Label = ui.get("inventory_item") as Label
	var tabs: TabContainer = ui.get("resident_tabs") as TabContainer
	var inventory_tab := -1
	for index in tabs.get_tab_count():
		if tabs.get_tab_title(index) == "Inventory":
			inventory_tab = index
			break
	check(inventory_tab >= 0, "resident details retain a named Inventory tab")
	ui_world.try_add_inventory_item("himp", "packed_berry", 2)
	ui_world.try_add_inventory_item("himp", "clover_sprig")
	ui_world.changed.emit()
	ui.call("_open_resident", 0)
	tabs.current_tab = inventory_tab
	var inventory_page := tabs.get_tab_control(inventory_tab) as ScrollContainer
	for size: Vector2i in [Vector2i(1200, 760), Vector2i(1600, 900)]:
		root.size = size
		await process_frame
		await process_frame
		var text := inventory_label.text
		var page_rect := inventory_page.get_global_rect()
		var label_rect := inventory_label.get_global_rect()
		check(text.contains("Slots used: 2 / 2")
			and text.contains("Packed berry   ×2 / 2")
			and text.contains("Clover sprig   ×1 / 2")
			and text.contains("Use: ")
			and inventory_label.autowrap_mode == TextServer.AUTOWRAP_WORD_SMART,
			"Inventory shows names, quantities, slots, and use rules at %s" % size)
		check(inventory_label.is_visible_in_tree() and label_rect.size.x <= page_rect.size.x + 1.0,
			"wrapped inventory content stays within its scrollable page at %s" % size)
	ui.queue_free()
	await process_frame
	root.size = saved_window_size

	for path in DirAccess.get_files_at(directory):
		DirAccess.remove_absolute(directory.path_join(path))
	DirAccess.remove_absolute(directory)
	for path in DirAccess.get_files_at(ui_directory):
		DirAccess.remove_absolute(ui_directory.path_join(path))
	DirAccess.remove_absolute(ui_directory)
	print("Resident inventory checks: %d failed" % failed)
	quit(1 if failed > 0 else 0)

func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failed += 1
		push_error("FAIL " + label)
