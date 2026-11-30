class_name VillagerCast
extends RefCounted

# The ten Wild Deep villagers (docs/characters.md) as data. Bios, voices and homes live in
# resources/cast_bios.json; walk sheets are in art/villagers/. Villagers are residents like any other:
# they act only through the world's validated actions, and their thoughts come from inference.

const BIOS_PATH := "res://resources/cast_bios.json"

static var _entries: Array = []

static func entries() -> Array:
	if _entries.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(BIOS_PATH))
		if parsed is Array:
			_entries = parsed
	return _entries

static func entry(villager_id: String) -> Dictionary:
	for bio: Variant in entries():
		if bio is Dictionary and str(bio.get("id", "")) == villager_id:
			return bio
	return {}

static func has(villager_id: String) -> bool:
	return not entry(villager_id).is_empty()

static func ids() -> Array[String]:
	var out: Array[String] = []
	for bio: Variant in entries():
		if bio is Dictionary:
			out.append(str(bio.get("id", "")))
	return out

# Walk sheet path, e.g. res://art/villagers/grum_ashbark.png.
static func sheet_path(villager_id: String) -> String:
	var bio := entry(villager_id)
	var art_name := str(bio.get("name", "")).to_lower().replace(" ", "_")
	return "res://art/villagers/%s.png" % art_name

static func home(villager_id: String) -> String:
	return str(entry(villager_id).get("home", ""))

# Short voice guide for the model: the bio's habits and voice line.
static func voice(villager_id: String) -> String:
	return str(entry(villager_id).get("voice", ""))

static func abilities(villager_id: String) -> String:
	var bio := entry(villager_id)
	return "%s; wants: %s" % [bio.get("role", "villager"), bio.get("wants", "")]

const QUIRKS_PATH := "res://resources/quirks.json"
static var _quirks: Dictionary = {}

# Small habits from the bio that supplement the Big Five (Kevin 2026-11-30); [] for anyone else.
static func quirks(id: String) -> Array:
	if _quirks.is_empty() and FileAccess.file_exists(QUIRKS_PATH):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(QUIRKS_PATH))
		if parsed is Dictionary:
			_quirks = parsed
	var found: Variant = _quirks.get(id, [])
	return (found as Array).duplicate() if found is Array else []

