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
	var pip: GladeResident = world._conversation_resident("pip")

	himp.spot = GladeWorld.LANDMARKS.berries
	himp.intent = "forage"
	world.foods.berries = 3
	world._arrive(himp)
	check(world.inventory_count("hazel", "packed_berry") == 0 and world.foods.berries == 2,
		"foraging eats berries and packs nothing")
	check(world.try_add_inventory_item("hazel", "packed_berry"),
		"a packed berry can still be carried as a generic item")
	world.foods.berries = 1
	world._refresh_decor()
	check(world.terrain.state_tiles.get_cell_atlas_coords(Vector2i(8, 6)) == Vector2i(3, 7)
		and world.terrain.state_tiles.get_cell_source_id(Vector2i(9, 6)) < 0,
		"the berry patch cue follows the remaining shared stock after eating")
	check(world.inventory_slot_count("hazel") == 1
		and world.can_add_inventory_item("hazel", "packed_berry"),
		"a stack occupies one inventory slot")
	check(world.try_add_inventory_item("hazel", "packed_berry")
		and world.inventory_count("hazel", "packed_berry") == 2,
		"packed berries stack to their defined maximum")
	check(not world.try_add_inventory_item("hazel", "packed_berry")
		and not world.try_add_inventory_item("hazel", "unknown_item"),
		"inventory rejects over-capacity stacks and unregistered items")
	check(world.try_add_inventory_item("hazel", "clover_sprig")
		and world.inventory_slot_count("hazel") == 2,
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
		"the clover patch cue follows the remaining shared stock after eating")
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
	check(inventory.get("slots_used", 0) == 1 and inventory.get("slot_capacity", 0) == GladeWorld.INVENTORY_SLOT_LIMIT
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
	check(saved_inventory.get("hazel", {}).get("packed_berry", 0) == 2
		and saved_inventory.get("hazel", {}).get("clover_sprig", 0) == 1,
		"save data stores item identifiers and integer quantities")
	world.free()

	var reopened: GladeWorld = WORLD.new()
	root.add_child(reopened)
	reopened.open_world(directory, false)
	check(reopened.inventory_count("hazel", "packed_berry") == 2
		and reopened.inventory_count("hazel", "clover_sprig") == 1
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
	check(legacy.inventory_count("hazel", "packed_berry") == 0
		and legacy.inventory_count("pip", "clover_sprig") == 1,
		"the legacy sprig flag migrates into a one-item stack and the retired berry flag is dropped")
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
	var slots: Array = ui.get("inventory_slots")
	ui_world.try_add_inventory_item("hazel", "packed_berry", 2)
	ui_world.try_add_inventory_item("hazel", "clover_sprig")
	ui_world.changed.emit()
	ui.call("_open_resident", ui_world.cast.find(ui_world._conversation_resident("hazel")))
	for size: Vector2i in [Vector2i(1200, 760), Vector2i(1600, 900)]:
		root.size = size
		await process_frame
		await process_frame
		check(slots.size() == GladeWorld.INVENTORY_SLOT_LIMIT and slots[0].tooltip_text.contains("Packed berry   ×2 / 2")
			and slots[1].tooltip_text.contains("Clover sprig   ×1 / 2")
			and slots[0].tooltip_text.contains("Use: "),
			"Inventory slots show names, quantities and use rules at %s" % size)
		check(slots[0].is_visible_in_tree() and slots[1].is_visible_in_tree()
			and slots[0].size == slots[1].size and absf(slots[0].size.x - slots[0].size.y) < 1.0 and slots[0].size.x <= 40.0,
			"the slots are small squares beside the name at %s (slot %s)" % [size, slots[0].size])
	# An item with art shows its own 16 x 16 sprite, unscaled, and its count.
	ui_world.try_add_inventory_item("hazel", "winter_kale", 3)
	ui_world.changed.emit()
	await process_frame
	await process_frame
	var kale_slot: PanelContainer = null
	for slot: PanelContainer in slots:
		if slot.tooltip_text.contains("Winter kale"):
			kale_slot = slot
	var kale_icon := kale_slot.get_node("Icon") as TextureRect if kale_slot != null else null
	check(kale_icon != null and kale_icon.texture != null and kale_icon.texture.get_size() == Vector2(16, 16)
		and kale_icon.stretch_mode == TextureRect.STRETCH_KEEP_CENTERED,
		"a winter kale slot shows the kale sprite at 1:1")
	check(kale_slot != null and (kale_slot.get_node("Label") as Label).text == "×3", "and its count")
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
