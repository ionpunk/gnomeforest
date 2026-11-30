class_name GladeTreeArt
extends Node

# Right-click chooser for tree sprite candidates, the tree counterpart of GladeVillage's chooser.
#
# A tree's "kind" is its atlas slot (for example tree_forest_3_0), which every tree stamped from
# that slot shares. Candidates live in res://art/trees/candidates/<kind>/<name>.png, found by
# listing the folder (no index file). A folder may hold any number of PNGs, or not exist at all.
# The player's pick is stored by file name in user://tree_art_choices.json.
#
# Only the sprite's texture and offset change. Pivots, navigation footprints, light occluders and
# daylight shadows keep the original atlas slot, so placement and footprints never move. A
# candidate of a different size stays anchored on the trunk base (bottom centre of the slot).
#
# Rejected candidates are moved, never deleted, to res://art/trees/candidates/rejected/<kind>/.

const CANDIDATE_DIR := "res://art/trees/candidates/"
const DEFAULT_CHOICES_PATH := "user://tree_art_choices.json"
const REJECTED_FOLDER := "rejected"
const DEFAULT_ID := 1000
const REJECT_BASE_ID := 2000
const SLOT_SIZE := 96.0

static var candidate_dir := CANDIDATE_DIR
static var choices_path := DEFAULT_CHOICES_PATH
static var _choices: Dictionary = {}
static var _choices_loaded := false

var world: GladeWorld
var feedback: GladePropFeedback
var forest_atlas: Texture2D
var chooser: PopupMenu
var confirm: ConfirmationDialog
var chooser_kind := ""
var pending_reject := ""

static func reset_choice_state(path: String) -> void:
	choices_path = path
	_choices = {}
	_choices_loaded = false

static func _load_choices() -> void:
	if _choices_loaded:
		return
	_choices_loaded = true
	_choices = {}
	if FileAccess.file_exists(choices_path):
		var file := FileAccess.open(choices_path, FileAccess.READ)
		var parsed: Variant = JSON.parse_string(file.get_as_text()) if file != null else null
		if parsed is Dictionary:
			_choices = parsed

static func _save_choices() -> void:
	var file := FileAccess.open(choices_path, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(_choices, "\t"))

static func kind_folder(kind: String) -> String:
	return "%s%s/" % [candidate_dir, kind]

# Candidate ids are file names without ".png", sorted. Missing folder means no candidates.
static func candidate_ids(kind: String) -> Array:
	var ids: Array = []
	var directory := DirAccess.open(kind_folder(kind))
	if directory == null:
		return ids
	for file_name in directory.get_files():
		if file_name.get_extension().to_lower() == "png":
			ids.append(file_name.get_basename())
	ids.sort()
	return ids

static func candidate_path(kind: String, candidate: String) -> String:
	return "%s%s.png" % [kind_folder(kind), candidate]

# The player's chosen candidate, or "" for the original atlas art. A choice whose file is gone
# (rejected, or removed by hand) reads as "".
static func chosen_candidate(kind: String) -> String:
	_load_choices()
	var choice := str(_choices.get(kind, ""))
	return choice if choice in candidate_ids(kind) else ""

static func set_chosen_candidate(kind: String, candidate: String) -> void:
	_load_choices()
	if candidate.is_empty():
		_choices.erase(kind)
	else:
		_choices[kind] = candidate
	_save_choices()

func setup(world_node: GladeWorld) -> void:
	world = world_node
	name = "TreeArt"
	_sync()

# The world rebuilds its terrain when a world is opened or reopened; follow the live one.
func _sync() -> void:
	if world == null or not is_instance_valid(world.terrain):
		feedback = null
		return
	if feedback != world.terrain.prop_feedback:
		feedback = world.terrain.prop_feedback
		forest_atlas = world.terrain.forest_props_atlas
		apply_all()

# ---- Tree kinds and hit testing ----

func _sync_guard() -> void:
	if world != null and (feedback == null or world.terrain == null or feedback != world.terrain.prop_feedback):
		_sync()

func _tree_props() -> Array[Dictionary]:
	var trees: Array[Dictionary] = []
	_sync_guard()
	if feedback == null:
		return trees
	for prop in feedback.props:
		if prop.kind == &"tree" and is_instance_valid(prop.sprite):
			trees.append(prop)
	return trees

# The original atlas texture is remembered on first sight so the default can always be restored.
func _default_texture(sprite: Sprite2D) -> AtlasTexture:
	if not sprite.has_meta("default_tree_texture"):
		sprite.set_meta("default_tree_texture", sprite.texture)
	return sprite.get_meta("default_tree_texture") as AtlasTexture

func kind_of(prop: Dictionary) -> String:
	var atlas_texture := _default_texture(prop.sprite as Sprite2D)
	if atlas_texture == null:
		return ""
	var source := "forest" if atlas_texture.atlas == forest_atlas else "terrain"
	return "tree_%s_%d_%d" % [source, int(atlas_texture.region.position.x) / 32,
		int(atlas_texture.region.position.y) / 32]

# Frontmost tree whose opaque pixels cover the point.
func prop_at(world_point: Vector2) -> Dictionary:
	var best := {}
	var best_y := -INF
	for prop in _tree_props():
		var sprite := prop.sprite as Sprite2D
		if not sprite.is_pixel_opaque(sprite.to_local(world_point)):
			continue
		var foot_y := (prop.pivot as Node2D).global_position.y
		if foot_y > best_y:
			best_y = foot_y
			best = prop
	return best

# ---- Applying art ----

func apply_all() -> void:
	for prop in _tree_props():
		_apply(prop)

func refresh_kind(kind: String) -> void:
	for prop in _tree_props():
		if kind_of(prop) == kind:
			_apply(prop)

func _apply(prop: Dictionary) -> void:
	var sprite := prop.sprite as Sprite2D
	var original := _default_texture(sprite)
	if original == null:
		return
	var kind := kind_of(prop)
	var choice := chosen_candidate(kind)
	var texture: Texture2D = null
	if not choice.is_empty():
		texture = GladeVillage.load_texture_file(candidate_path(kind, choice))
	if texture == null:
		sprite.texture = original
		sprite.offset = Vector2.ZERO
		return
	sprite.texture = texture
	# Keep the trunk base where the original slot's base is.
	sprite.offset = Vector2(0, (SLOT_SIZE - texture.get_height()) * 0.5)

# ---- Chooser menu ----

# Opens the menu for the tree under the point. Returns true when a menu opened.
func open_chooser(world_point: Vector2, screen_point: Vector2i) -> bool:
	var prop := prop_at(world_point)
	if prop.is_empty():
		return false
	chooser_kind = kind_of(prop)
	if chooser_kind.is_empty():
		return false
	_ensure_nodes()
	_fill_menu()
	chooser.popup(Rect2i(screen_point, Vector2i.ZERO))
	return true

func _ensure_nodes() -> void:
	if chooser == null:
		chooser = PopupMenu.new()
		chooser.name = "TreeChooser"
		chooser.id_pressed.connect(_on_chooser_id_pressed)
		add_child(chooser)
	if confirm == null:
		confirm = ConfirmationDialog.new()
		confirm.name = "TreeRejectConfirm"
		confirm.ok_button_text = "Move aside"
		confirm.confirmed.connect(_on_reject_confirmed)
		add_child(confirm)

func _fill_menu() -> void:
	chooser.clear()
	var ids := candidate_ids(chooser_kind)
	chooser.add_item("%s: choose a look" % chooser_kind, -1)
	chooser.set_item_disabled(0, true)
	if ids.is_empty():
		chooser.add_item("No candidates yet (art/trees/candidates/%s/)" % chooser_kind, -2)
		chooser.set_item_disabled(chooser.item_count - 1, true)
		ReworkArtLedger.append_menu_items(chooser, chooser_kind)
		return
	var current := chosen_candidate(chooser_kind)
	chooser.add_radio_check_item("Original art", DEFAULT_ID)
	chooser.set_item_checked(chooser.item_count - 1, current.is_empty())
	for position in ids.size():
		var candidate := str(ids[position])
		chooser.add_icon_radio_check_item(_thumbnail(chooser_kind, candidate), "Look %s" % candidate, position)
		chooser.set_item_checked(chooser.item_count - 1, candidate == current)
	chooser.add_separator()
	for position in ids.size():
		chooser.add_item("Reject look %s..." % ids[position], REJECT_BASE_ID + position)
	ReworkArtLedger.append_menu_items(chooser, chooser_kind)

func _thumbnail(kind: String, candidate: String) -> Texture2D:
	var texture := GladeVillage.load_texture_file(candidate_path(kind, candidate))
	if texture == null:
		return null
	var image := texture.get_image()
	if image.get_width() > 64 or image.get_height() > 64:
		# Menu thumbnails only; the sprite itself is never resized.
		var factor := 64.0 / maxf(image.get_width(), image.get_height())
		image.resize(maxi(1, int(image.get_width() * factor)), maxi(1, int(image.get_height() * factor)),
			Image.INTERPOLATE_NEAREST)
	return ImageTexture.create_from_image(image)

func _on_chooser_id_pressed(id: int) -> void:
	var ids := candidate_ids(chooser_kind)
	if ReworkArtLedger.handle_menu_id(id, chooser_kind, "tree", chooser_kind):
		return
	if id == DEFAULT_ID:
		choose_candidate(chooser_kind, "")
	elif id >= REJECT_BASE_ID and id - REJECT_BASE_ID < ids.size():
		request_reject(chooser_kind, str(ids[id - REJECT_BASE_ID]))
	elif id >= 0 and id < ids.size():
		choose_candidate(chooser_kind, str(ids[id]))

func choose_candidate(kind: String, candidate: String) -> void:
	set_chosen_candidate(kind, candidate)
	refresh_kind(kind)

# ---- Rejecting (recoverable) ----

# Asks before moving a candidate aside.
func request_reject(kind: String, candidate: String) -> void:
	_ensure_nodes()
	pending_reject = candidate
	chooser_kind = kind
	var selected := " It is the look currently shown; the original art returns." \
		if chosen_candidate(kind) == candidate else ""
	confirm.dialog_text = ("Move look %s of %s aside?%s\nThe file goes to %s/%s/ and can be moved back by hand."
		% [candidate, kind, selected, REJECTED_FOLDER, kind])
	confirm.popup_centered()

func _on_reject_confirmed() -> void:
	if not pending_reject.is_empty():
		reject_candidate(chooser_kind, pending_reject)
	pending_reject = ""

# Moves the candidate (and its Godot import file, if any) into rejected/<kind>/. Returns true when
# the PNG moved. A rejected selected look reverts the kind to the original art.
func reject_candidate(kind: String, candidate: String) -> bool:
	if candidate not in candidate_ids(kind):
		return false
	var source := candidate_path(kind, candidate)
	var rejected_folder := "%s%s/%s/" % [candidate_dir, REJECTED_FOLDER, kind]
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(rejected_folder))
	# Godot should not import rejected art; the folder is ignored by the editor.
	var ignore_marker := "%s%s/.gdignore" % [candidate_dir, REJECTED_FOLDER]
	if not FileAccess.file_exists(ignore_marker):
		var marker := FileAccess.open(ignore_marker, FileAccess.WRITE)
		if marker != null:
			marker.close()
	var target := rejected_folder + candidate + ".png"
	var suffix := 2
	while FileAccess.file_exists(target):
		target = "%s%s_%d.png" % [rejected_folder, candidate, suffix]
		suffix += 1
	if DirAccess.rename_absolute(ProjectSettings.globalize_path(source), ProjectSettings.globalize_path(target)) != OK:
		return false
	if FileAccess.file_exists(source + ".import"):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(source + ".import"))
	_load_choices()
	if str(_choices.get(kind, "")) == candidate:
		set_chosen_candidate(kind, "")
	refresh_kind(kind)
	return true
