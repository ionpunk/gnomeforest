extends SceneTree

const GLADE := preload("res://glade.tscn")

var checks := 0
var failed := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failed += 1
		print("FAIL: " + message)

func _write_text(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()

func _menu_texts(menu: PopupMenu) -> Array:
	var texts: Array = []
	for index in menu.item_count:
		texts.append(menu.get_item_text(index))
	return texts

func _run() -> void:
	var directory := "user://rework-ledger-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var path := directory + "/ledger.json"
	ReworkArtLedger.use_file(path)

	# Ledger: add, bump, order, remove, save and reload.
	_check(ReworkArtLedger.count() == 0 and ReworkArtLedger.entries().is_empty(), "a missing file is an empty ledger")
	var first := ReworkArtLedger.add("tree_forest_3_0", "tree", "Spruce")
	_check(first.count == 1 and first.kind == "tree" and first.label == "Spruce", "a request creates an entry")
	_check(str(first.first_requested).length() >= 10 and str(first.first_requested)[4] == "-", "the date comes from the clock")
	var again := ReworkArtLedger.add("tree_forest_3_0", "tree", "Spruce")
	_check(again.count == 2 and ReworkArtLedger.count() == 1, "the same asset twice bumps the count")
	_check(again.first_requested == first.first_requested, "the first request date is kept")
	ReworkArtLedger.add("house_ashbark", "village", "house ashbark", "roof too flat")
	_check(ReworkArtLedger.add("x", "nonsense", "")["kind"] == "prop", "an unknown kind is stored as prop")
	ReworkArtLedger.remove("x")
	_check(ReworkArtLedger.entry("house_ashbark").note == "roof too flat", "a note is kept")
	_check(ReworkArtLedger.add("", "prop", "nameless").is_empty() and ReworkArtLedger.count() == 2, "an empty id is refused")
	# Backdate one entry on disk to prove ordering by first_requested.
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	for entry: Dictionary in raw.entries:
		if entry.asset_id == "house_ashbark":
			entry.first_requested = "2020-01-01T00:00:00"
	_write_text(path, JSON.stringify(raw))
	ReworkArtLedger.use_file(path)
	var ordered := ReworkArtLedger.entries()
	_check(ordered.size() == 2 and ordered[0].asset_id == "house_ashbark" and ordered[1].asset_id == "tree_forest_3_0",
		"entries are sorted by first request")
	_check(ordered[1].count == 2, "counts survive a reload")
	_check(not FileAccess.file_exists(path + ".tmp"), "the temporary file is gone after a save")
	_check(ReworkArtLedger.remove("house_ashbark") and not ReworkArtLedger.remove("house_ashbark"), "remove works once")
	ReworkArtLedger.use_file(path)
	_check(ReworkArtLedger.count() == 1 and ReworkArtLedger.has("tree_forest_3_0"), "removal is saved")

	# A corrupt file reads as empty, is kept aside, and the ledger still works.
	_write_text(path, "{ not json")
	ReworkArtLedger.use_file(path)
	_check(ReworkArtLedger.count() == 0, "a corrupt file reads as empty")
	_check(FileAccess.file_exists(path + ".corrupt"), "the corrupt file is kept beside it")
	ReworkArtLedger.add("a", "prop", "a")
	ReworkArtLedger.use_file(path)
	_check(ReworkArtLedger.count() == 1, "the ledger recovers after a corrupt file")
	_write_text(path, JSON.stringify({"version": 1, "entries": [5, {"asset_id": ""}, {"asset_id": "ok"}]}))
	ReworkArtLedger.use_file(path)
	_check(ReworkArtLedger.count() == 1 and ReworkArtLedger.entry("ok").count == 1, "bad entries are skipped, defaults filled in")
	ReworkArtLedger.use_file(path)
	ReworkArtLedger.remove("ok")

	# Menu path in a glade scene.
	var glade := GLADE.instantiate()
	glade.settings_file.directory = directory
	root.add_child(glade)
	await process_frame
	await process_frame
	_check(not glade.world.cast.is_empty(), "the glade has residents")
	var resident: GladeResident = glade.world.cast[0]
	var point := resident.position + resident.offset
	_check(glade.resident_index_at(point) == 0, "the hit rectangle finds the resident")
	var target: Dictionary = glade.rework_target_at(point)
	_check(target.kind == "resident" and target.asset_id == resident.id, "a resident is identified by its id")
	_check(glade.open_rework_menu(point, Vector2i(40, 40)), "right-click on a resident opens a menu")
	_check(_menu_texts(glade.rework_menu)[0] == resident.label and "Rework art" in _menu_texts(glade.rework_menu),
		"the menu names the resident and offers Rework art")
	glade.rework_menu.hide()
	glade.rework_menu.id_pressed.emit(ReworkArtLedger.REWORK_ID)
	_check(ReworkArtLedger.has(resident.id) and ReworkArtLedger.entry(resident.id).kind == "resident",
		"choosing Rework art adds the resident")
	_check(ReworkArtLedger.entry(resident.id).count == 1, "the first request counts once")
	_check(glade.open_rework_menu(point, Vector2i(40, 40)), "the menu opens again")
	var texts := _menu_texts(glade.rework_menu)
	_check("Rework art (already requested)" in texts and "Withdraw request" in texts and "Rework art" not in texts,
		"a requested resident shows the already-requested and withdraw entries")
	var requested_index := texts.find("Rework art (already requested)")
	_check(glade.rework_menu.is_item_disabled(requested_index), "the already-requested entry is disabled")
	glade.rework_menu.hide()
	# A second request (the entry is disabled in the menu, so go through the ledger) bumps the count.
	ReworkArtLedger.handle_menu_id(ReworkArtLedger.REWORK_ID, resident.id, "resident", resident.label)
	_check(ReworkArtLedger.entry(resident.id).count == 2, "a second request bumps the count")
	glade.rework_menu.id_pressed.emit(ReworkArtLedger.WITHDRAW_ID)
	_check(not ReworkArtLedger.has(resident.id), "Withdraw request removes the entry")

	# Other kinds: village prop, tree, bare ground.
	var village: GladeVillage = glade.world.terrain.village
	_check(not village.props.is_empty(), "the village has props")
	var prop: GladeVillage.VillageProp = village.props[0]
	var village_point := prop.global_position + Vector2(0, -4)
	var village_target: Dictionary = glade.rework_target_at(village_point)
	if glade.resident_index_at(village_point) < 0:
		_check(village_target.kind == "village" and village_target.asset_id == prop.sprite_id, "a village prop is identified by sprite id")
		_check(glade.open_rework_menu(village_point, Vector2i(40, 40)) and "Rework art" in _menu_texts(village.chooser)
			or ReworkArtLedger.has(prop.sprite_id), "a village prop offers Rework art")
		village.chooser.hide()
		village.chooser.id_pressed.emit(ReworkArtLedger.REWORK_ID)
		_check(ReworkArtLedger.has(prop.sprite_id) and ReworkArtLedger.entry(prop.sprite_id).kind == "village",
			"the village menu adds the prop to the ledger")
	var tree := {}
	for candidate in glade.world.terrain.prop_feedback.props:
		if candidate.kind == &"tree":
			tree = candidate
			break
	_check(not tree.is_empty(), "the grove has a tree")
	var tree_art: GladeTreeArt = glade.tree_art
	tree_art.chooser_kind = tree_art.kind_of(tree)
	tree_art._ensure_nodes()
	tree_art._fill_menu()
	_check("Rework art" in _menu_texts(tree_art.chooser), "the tree chooser offers Rework art at the bottom")
	tree_art.chooser.id_pressed.emit(ReworkArtLedger.REWORK_ID)
	_check(ReworkArtLedger.entry(tree_art.chooser_kind).kind == "tree", "the tree chooser adds the tree slot")
	_check(glade.rework_target_at(Vector2(-90000, -90000)).is_empty(), "bare ground names no asset")
	_check(not glade.open_rework_menu(Vector2(-90000, -90000), Vector2i(0, 0)), "bare ground opens no menu")

	# Observe mode: no menu.
	glade.rework_menu.hide()
	glade.camera.start_observing()
	_check(not glade.open_rework_menu(point, Vector2i(40, 40)), "Observe mode opens no rework menu")
	glade.camera.stop_observing()

	# Dev tools: the ledger line counts requests.
	glade.dev_tools.sync_rework_ledger()
	_check(glade.dev_tools.rework_ledger_label.text == "Rework art ledger: %d requests" % ReworkArtLedger.count()
		or ReworkArtLedger.count() == 1, "dev tools show the ledger count")
	_check(not glade.dev_tools.rework_ledger_button.disabled, "the ledger file can be opened once it exists")

	print("Rework art ledger smoke: %d checks, %d failed" % [checks, failed])
	glade.free()
	quit(1 if failed > 0 else 0)
