class_name UniqueArt
extends RefCounted

# Art pools where no sprite is used twice (Kevin 2026-11-30) and a right-click choice is remembered,
# like the tree and village choosers. A pool is a folder of candidate PNGs (for example
# res://art/water/bank/stones/). Each placement has a stable key ("bank:stones:812,-14"). The
# player's pick for a key is stored in user://unique_art_choices.json; every other placement takes
# the next candidate nobody uses yet. A placement left without art stays bare.
# Rejected candidates are moved, never deleted, to <pool>/../rejected/<pool name>/.

const DEFAULT_CHOICES_PATH := "user://unique_art_choices.json"

static var choices_path := DEFAULT_CHOICES_PATH
static var _choices: Dictionary = {}
static var _loaded := false

static func reset_choice_state(path: String) -> void:
	choices_path = path
	_choices = {}
	_loaded = false

static func _load() -> void:
	if _loaded:
		return
	_loaded = true
	_choices = {}
	if FileAccess.file_exists(choices_path):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(choices_path))
		if parsed is Dictionary:
			_choices = parsed

static func _save() -> void:
	var file := FileAccess.open(choices_path, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(_choices, "\t"))

# Candidate names (file names without .png), sorted. A missing folder has none.
static func candidates(pool: String) -> Array:
	var names: Array = []
	var directory := DirAccess.open(pool)
	if directory == null:
		return names
	for file_name in directory.get_files():
		if file_name.get_extension().to_lower() == "png":
			names.append(file_name.get_basename())
	names.sort()
	return names

# Inventory items (Kevin 2026-11-30): one artwork in use per item, spares kept in
# art/items/<item_id>/ for switching by hand. The look in use is remembered under "item:<item_id>".
const ITEM_DIR := "res://art/items/"

static func item_pool(item_id: String) -> String:
	return ITEM_DIR + item_id + "/"

static func item_key(item_id: String) -> String:
	return "item:" + item_id

static func item_texture(item_id: String) -> Texture2D:
	var assigned := assign([[item_key(item_id), item_pool(item_id)]])
	if not assigned.has(item_key(item_id)):
		return null
	return GladeVillage.load_texture_file(path_of(item_pool(item_id), assigned[item_key(item_id)]))

static func path_of(pool: String, candidate: String) -> String:
	return pool.path_join(candidate + ".png")

static func chosen(key: String) -> String:
	_load()
	return str(_choices.get(key, ""))

static func choose(key: String, candidate: String) -> void:
	_load()
	if candidate.is_empty():
		_choices.erase(key)
	else:
		_choices[key] = candidate
	_save()

# Gives each key (in priority order) its own candidate from its pool: first the remembered picks
# (a pick already taken by an earlier key is ignored), then the next unused candidates in order.
# keys: Array of [key, pool]. Returns {key: candidate}; keys without art are left out.
static func assign(keys: Array) -> Dictionary:
	var result := {}
	var taken := {}  # pool -> {candidate: true}
	var pools := {}
	for entry: Array in keys:
		var pool := str(entry[1])
		if not pools.has(pool):
			pools[pool] = candidates(pool)
			taken[pool] = {}
	for entry: Array in keys:
		var key := str(entry[0])
		var pool := str(entry[1])
		var pick := chosen(key)
		if not pick.is_empty() and (pools[pool] as Array).has(pick) and not (taken[pool] as Dictionary).has(pick):
			result[key] = pick
			taken[pool][pick] = true
	var cursor := {}
	for entry: Array in keys:
		var key := str(entry[0])
		if result.has(key):
			continue
		var pool := str(entry[1])
		var names: Array = pools[pool]
		var index: int = cursor.get(pool, 0)
		while index < names.size() and (taken[pool] as Dictionary).has(names[index]):
			index += 1
		cursor[pool] = index + 1
		if index < names.size():
			result[key] = names[index]
			taken[pool][names[index]] = true
	return result

# Moves a candidate out of its pool so it is never offered again. Returns true when moved.
static func reject(pool: String, candidate: String) -> bool:
	var source := ProjectSettings.globalize_path(path_of(pool, candidate))
	if not FileAccess.file_exists(source):
		return false
	var rejected_dir := ProjectSettings.globalize_path(pool.trim_suffix("/").get_base_dir().path_join("rejected").path_join(pool.trim_suffix("/").get_file()))
	DirAccess.make_dir_recursive_absolute(rejected_dir)
	var ok := DirAccess.rename_absolute(source, rejected_dir.path_join(candidate + ".png")) == OK
	if ok and FileAccess.file_exists(source + ".import"):
		DirAccess.remove_absolute(source + ".import")
	return ok

# Menu thumbnail at most 64 px (viewing only; sprites are never resized).
static func thumbnail(pool: String, candidate: String) -> Texture2D:
	var texture := GladeVillage.load_texture_file(path_of(pool, candidate))
	if texture == null:
		return null
	var image := texture.get_image()
	if image.get_width() > 64 or image.get_height() > 64:
		var factor := 64.0 / maxf(image.get_width(), image.get_height())
		image.resize(maxi(1, int(image.get_width() * factor)), maxi(1, int(image.get_height() * factor)),
			Image.INTERPOLATE_NEAREST)
	return ImageTexture.create_from_image(image)
