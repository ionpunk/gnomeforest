class_name ReworkArtLedger
extends RefCounted

# A record of assets whose art the player wants reworked ("Rework art" in the right-click menus).
# Nothing is generated from the game: the ledger is a JSON file to read later and turn into
# spritegen runs (see docs/FOREST-SPRITES.md).
#
# user://rework_art_ledger.json: {"version": 1, "entries": [{asset_id, kind, label,
# first_requested, count, note}]}. kind is resident, tree, landmark, prop or village.

const DEFAULT_PATH := "user://rework_art_ledger.json"
const VERSION := 1
const KINDS: Array[String] = ["resident", "tree", "landmark", "prop", "village"]
# Menu item ids shared by every right-click menu that offers the entry.
const REWORK_ID := 3000
const WITHDRAW_ID := 3001

static var ledger_path := DEFAULT_PATH
static var _entries: Array = []
static var _loaded := false

# Points the ledger at another file (tests) and forgets what was loaded.
static func use_file(path: String) -> void:
	ledger_path = path
	_entries = []
	_loaded = false

static func _load() -> void:
	if _loaded:
		return
	_loaded = true
	_entries = []
	if not FileAccess.file_exists(ledger_path):
		return
	var file := FileAccess.open(ledger_path, FileAccess.READ)
	if file == null:
		return
	var parser := JSON.new()
	var parsed: Variant = parser.data if parser.parse(file.get_as_text()) == OK else null
	file.close()
	if not parsed is Dictionary or not (parsed as Dictionary).get("entries") is Array:
		# Corrupt or foreign file: keep a copy beside it and start empty.
		DirAccess.rename_absolute(ProjectSettings.globalize_path(ledger_path),
			ProjectSettings.globalize_path(ledger_path + ".corrupt"))
		return
	for raw: Variant in (parsed as Dictionary).entries:
		if raw is Dictionary and not str((raw as Dictionary).get("asset_id", "")).is_empty():
			var entry: Dictionary = raw
			_entries.append({
				"asset_id": str(entry.asset_id),
				"kind": str(entry.get("kind", "prop")),
				"label": str(entry.get("label", entry.asset_id)),
				"first_requested": str(entry.get("first_requested", "")),
				"count": maxi(1, int(entry.get("count", 1))),
				"note": str(entry.get("note", "")),
			})

# Written to a temporary file and moved over the ledger, so a crash never leaves half a file.
static func _save() -> bool:
	var temporary := ledger_path + ".tmp"
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify({"version": VERSION, "entries": _entries}, "\t"))
	file.flush()
	var failed := file.get_error() != OK
	file.close()
	if failed:
		return false
	return DirAccess.rename_absolute(ProjectSettings.globalize_path(temporary),
		ProjectSettings.globalize_path(ledger_path)) == OK

static func _find(asset_id: String) -> int:
	for index in _entries.size():
		if str(_entries[index].asset_id) == asset_id:
			return index
	return -1

static func has(asset_id: String) -> bool:
	_load()
	return _find(asset_id) >= 0

static func count() -> int:
	_load()
	return _entries.size()

static func entry(asset_id: String) -> Dictionary:
	_load()
	var index := _find(asset_id)
	return (_entries[index] as Dictionary).duplicate() if index >= 0 else {}

# Entries oldest request first (ties by asset id).
static func entries() -> Array:
	_load()
	var sorted := _entries.duplicate(true)
	sorted.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a.first_requested != b.first_requested:
			return a.first_requested < b.first_requested
		return a.asset_id < b.asset_id)
	return sorted

# Records a request. A repeated request for the same asset only raises its count.
static func add(asset_id: String, kind: String, label: String, note: String = "") -> Dictionary:
	_load()
	if asset_id.is_empty():
		return {}
	var index := _find(asset_id)
	if index >= 0:
		_entries[index].count = int(_entries[index].count) + 1
		if not note.is_empty():
			_entries[index].note = note
	else:
		_entries.append({
			"asset_id": asset_id,
			"kind": kind if kind in KINDS else "prop",
			"label": label if not label.is_empty() else asset_id,
			"first_requested": Time.get_datetime_string_from_system(),
			"count": 1,
			"note": note,
		})
		index = _entries.size() - 1
	_save()
	return (_entries[index] as Dictionary).duplicate()

static func remove(asset_id: String) -> bool:
	_load()
	var index := _find(asset_id)
	if index < 0:
		return false
	_entries.remove_at(index)
	_save()
	return true

# ---- Right-click menu helpers ----

# Appends the ledger entries to the bottom of an art menu.
static func append_menu_items(menu: PopupMenu, asset_id: String) -> void:
	if menu.item_count > 0:
		menu.add_separator()
	if has(asset_id):
		menu.add_item("Rework art (already requested)", REWORK_ID)
		menu.set_item_disabled(menu.item_count - 1, true)
		menu.add_item("Withdraw request", WITHDRAW_ID)
	else:
		menu.add_item("Rework art", REWORK_ID)

# Applies a pressed menu id. Returns true when the id belonged to the ledger.
static func handle_menu_id(id: int, asset_id: String, kind: String, label: String) -> bool:
	if id == REWORK_ID:
		add(asset_id, kind, label)
		return true
	if id == WITHDRAW_ID:
		remove(asset_id)
		return true
	return false
