class_name CastCarousel
extends AcceptDialog

# "About the characters": a carousel of the cast. Residents already in the grove come first, with
# live information (activity, mood, needs, latest thought); the Wild Deep villagers follow with
# concept art and a bio from resources/cast_bios.json. Concept art is only ever shown at or below
# its native size.

const BIOS_PATH := "res://resources/cast_bios.json"
# Concept art for the animals (Kevin's picks 2026-11-30, docs/concept/cast/). An animal without an
# entry, or whose file is missing, shows its framed sprite portrait instead.
const ANIMAL_ART := {
	"pip": "res://docs/concept/cast/fluffy_rabbit.png", "bramble": "res://docs/concept/cast/bramble_hedgehog.png",
	"moss": "res://docs/concept/cast/moss_frog.png", "owl": "res://docs/concept/cast/sable_owl.png",
	"scratchy": "res://docs/concept/cast/scratchy_cat.png", "wolfy": "res://docs/concept/cast/wolfy_wolf.png",
	"rowan": "res://docs/concept/cast/rowan_fox.png", "ripple": "res://docs/concept/cast/ripple_fish.png",
}
const ART_BOX := Vector2(300, 400)
const CREAM := Color("#f1e6c9")
const MUTED := Color("#b9b49a")
const GOLD := Color("#d6ae70")

var world: GladeWorld
var portrait_for: Callable  # (resident index) -> Texture2D or null
var entries: Array[Dictionary] = []
var index := 0
var art: TextureRect
var name_label: Label
var role_label: Label
var bio_label: Label
var live_label: Label
var counter_label: Label
var previous_button: Button
var next_button: Button

func setup(game_world: GladeWorld, portrait_source: Callable) -> void:
	world = game_world
	portrait_for = portrait_source
	title = "About the characters"
	ok_button_text = "Close"
	wrap_controls = false
	min_size = Vector2i(820, 520)
	size = Vector2i(840, 540)
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 18)
	add_child(body)
	art = TextureRect.new()
	art.name = "CastArt"
	art.custom_minimum_size = ART_BOX
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	art.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	body.add_child(art)
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 6)
	body.add_child(column)
	name_label = _label(22, CREAM)
	column.add_child(name_label)
	role_label = _label(14, GOLD)
	column.add_child(role_label)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(400, 260)
	column.add_child(scroll)
	var scroll_body := VBoxContainer.new()
	scroll_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll_body.add_theme_constant_override("separation", 10)
	scroll.add_child(scroll_body)
	bio_label = _label(14, CREAM)
	bio_label.custom_minimum_size.x = 380
	scroll_body.add_child(bio_label)
	live_label = _label(13, MUTED)
	live_label.custom_minimum_size.x = 380
	scroll_body.add_child(live_label)
	var nav := HBoxContainer.new()
	nav.add_theme_constant_override("separation", 10)
	column.add_child(nav)
	previous_button = Button.new()
	previous_button.name = "PreviousCharacter"
	previous_button.text = "< Previous"
	previous_button.pressed.connect(func() -> void: show_entry(index - 1))
	nav.add_child(previous_button)
	counter_label = _label(13, MUTED)
	counter_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	counter_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	nav.add_child(counter_label)
	next_button = Button.new()
	next_button.name = "NextCharacter"
	next_button.text = "Next >"
	next_button.pressed.connect(func() -> void: show_entry(index + 1))
	nav.add_child(next_button)
	rebuild_entries()

func _label(pixels: int, color: Color) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", pixels)
	label.add_theme_color_override("font_color", color)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return label

func rebuild_entries() -> void:
	entries.clear()
	var in_grove := {}
	for resident_index in world.cast.size():
		var resident: GladeResident = world.cast[resident_index]
		in_grove[resident.id] = true
		entries.append({"resident": resident, "resident_index": resident_index})
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(BIOS_PATH))
	if parsed is Array:
		for bio: Variant in parsed:
			if bio is Dictionary and not in_grove.has(str(bio.get("id", ""))):
				entries.append({"bio": bio})
	index = clampi(index, 0, maxi(entries.size() - 1, 0))

func open_carousel(start_id := "") -> void:
	rebuild_entries()
	for entry_index in entries.size():
		var entry := entries[entry_index]
		if entry.has("resident") and (entry.resident as GladeResident).id == start_id:
			index = entry_index
	show_entry(index)
	popup_centered(Vector2i(840, 540))

func show_entry(new_index: int) -> void:
	if entries.is_empty():
		return
	index = posmod(new_index, entries.size())
	var entry := entries[index]
	counter_label.text = "%d / %d" % [index + 1, entries.size()]
	if entry.has("resident"):
		_show_resident(entry.resident as GladeResident, int(entry.resident_index))
	else:
		_show_villager(entry.bio as Dictionary)

func _show_resident(resident: GladeResident, resident_index: int) -> void:
	name_label.text = resident.label
	if VillagerCast.has(resident.id):
		var bio := VillagerCast.entry(resident.id)
		name_label.text = str(bio.get("name", resident.label))
		role_label.text = "%s · %s" % [bio.get("role", ""), bio.get("who", "")]
		art.texture = _load_art(str(bio.get("art", "")))
		bio_label.text = "%s\n\nWants: %s\nFears: %s\nVoice: %s" % [bio.get("backstory", ""),
			bio.get("wants", ""), bio.get("fears", ""), bio.get("voice", "")]
	else:
		role_label.text = "Resident of the grove · %s" % resident.species
		var concept: Texture2D = null
		if ANIMAL_ART.has(resident.id) and FileAccess.file_exists(str(ANIMAL_ART[resident.id])):
			concept = _load_art(str(ANIMAL_ART[resident.id]))
		art.texture = concept if concept != null else (portrait_for.call(resident_index) if portrait_for.is_valid() else null)
		bio_label.text = "%s.\n\n%s" % [resident.profile_abilities(), resident.thought_voice()]
	refresh_live()

# Live facts for a resident in the grove: what they are doing, how they feel, the latest thought.
func refresh_live() -> void:
	var entry := entries[index]
	if not entry.has("resident"):
		return
	var resident: GladeResident = entry.resident
	var lines := PackedStringArray()
	lines.append("Doing: %s" % world.activity(resident))
	lines.append("Mood: %s" % resident.mood_cue())
	lines.append("Needs: %s" % NeedsTraits.summary(world.need_values(resident)))
	lines.append("Latest thought: %s" % (("“%s”" % resident.thought) if not resident.thought.is_empty()
		else "none yet"))
	live_label.text = "\n".join(lines)

func _show_villager(bio: Dictionary) -> void:
	name_label.text = str(bio.get("name", ""))
	role_label.text = "%s · %s" % [bio.get("role", ""), bio.get("who", "")]
	art.texture = _load_art(str(bio.get("art", "")))
	bio_label.text = "%s\n\nWants: %s\nFears: %s\nVoice: %s" % [bio.get("backstory", ""),
		bio.get("wants", ""), bio.get("fears", ""), bio.get("voice", "")]
	live_label.text = "Not in the grove yet: no live thoughts or needs."

# Concept art stays at native size, or is scaled down to fit the box; never enlarged.
func _load_art(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		var imported: Variant = load(path)
		if imported is Texture2D:
			return _fit_down(imported)
	var image := Image.load_from_file(ProjectSettings.globalize_path(path))
	return _fit_down(ImageTexture.create_from_image(image)) if image != null else null

func _fit_down(texture: Texture2D) -> Texture2D:
	var size := texture.get_size()
	var factor := minf(1.0, minf(ART_BOX.x / size.x, ART_BOX.y / size.y))
	if factor >= 1.0:
		return texture
	var image := texture.get_image()
	image.resize(maxi(1, roundi(size.x * factor)), maxi(1, roundi(size.y * factor)), Image.INTERPOLATE_LANCZOS)
	return ImageTexture.create_from_image(image)
