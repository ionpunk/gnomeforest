class_name SituationalAwareness
extends RefCounted

# Compact "what is around me" summary for resident thoughts.
#
# Instead of listing every tree and stump, the world reports one sighting per object and this class
# turns the sightings near a resident into a few density words plus a short list of notable things
# close by. The output stays small however much scenery the game grows.
#
# To add a new kind of thing to the game:
#   1. Make the world report it as sightings: {"kind": &"fish", "pos": Vector2, "name": "...", "state": "..."}
#      (register a source with GladeWorld.register_awareness_source; no other code changes).
#   2. Optionally add a KINDS entry to tune its wording. Without one, the kind still appears,
#      named after its id, with the default none/few/some/many words.

const TILE := 32.0
const RADIUS_TILES := 8
const CLOSE_TILES := 3.0
const ADJACENT_TILES := 1.5
const MAX_DENSITY_KINDS := 12
const MAX_CLOSE := 5

# Extra lists beside close_by. A kind with "section" and "reach" (tiles) is listed in that section
# instead of close_by and may be seen farther away. SECTIONS gives each section's list size.
const SECTIONS := {"close_by": MAX_CLOSE, "neighbours": 3, "recent_signs": 2}

# label: the word shown to the model. cuts: smallest count for words[1], words[2], words[3].
# words: none-to-most vocabulary. notable: list individual sightings that are close by.
# hidden: counted nowhere (use to silence a kind without removing its source).
# density: false keeps a kind out of the density list (it can still be notable).
const DEFAULT_WORDS := ["none", "few", "some", "many"]
const DEFAULT_CUTS := [1, 3, 8]
const KINDS := {
	&"trees": {"label": "trees", "words": ["none", "sparse", "scattered", "dense"], "cuts": [1, 5, 14]},
	&"rocks": {"label": "rocks", "cuts": [1, 3, 7]},
	&"mushrooms": {"label": "mushrooms", "cuts": [1, 4, 9]},
	&"logs": {"label": "logs and stumps", "cuts": [1, 2, 4]},
	&"bushes": {"label": "bushes", "cuts": [1, 3, 7]},
	&"ferns": {"label": "ferns", "cuts": [1, 3, 7]},
	&"flowers": {"label": "wildflowers", "cuts": [1, 4, 10]},
	&"undergrowth": {"label": "ground cover", "cuts": [1, 6, 16]},
	&"tall_grass": {"label": "tall grass", "notable": true, "cuts": [1, 2, 4]},
	&"water": {"label": "water", "words": ["none", "a little", "some", "plenty"], "cuts": [1, 6, 20], "notable": true},
	&"insects": {"label": "insects", "cuts": [1, 2, 4]},
	&"fireflies": {"label": "fireflies", "cuts": [1, 3, 6]},
	&"dragonflies": {"label": "dragonflies", "cuts": [1, 2, 4]},
	&"mice": {"label": "field mice", "cuts": [1, 2, 3]},
	&"food": {"label": "food", "notable": true, "density": false},
	&"garden": {"label": "garden", "notable": true, "density": false},
	&"neighbours": {"label": "neighbour", "notable": true, "density": false,
		"section": "neighbours", "reach": 8.0},
	&"recent_signs": {"label": "recent sign", "notable": true, "density": false,
		"section": "recent_signs", "reach": 8.0},
}

# Compass words for a world-space offset (y grows downward, so positive y is south).
const COMPASS := ["east", "south-east", "south", "south-west", "west", "north-west", "north", "north-east"]

# sightings: Array of {"kind": StringName, "pos": Vector2, "name"?: String, "state"?: String}
# from: the resident's position in the same space. self_id: a sighting carrying this "id" is the
# resident itself and is skipped. Returns a small, deterministic Dictionary.
static func summarize(sightings: Array, from: Vector2, kinds: Dictionary = KINDS,
		self_id := "") -> Dictionary:
	var radius := RADIUS_TILES * TILE
	var counts := {}
	var close := {}  # section -> Array of {distance, kind, sighting, offset}
	for sighting: Variant in sightings:
		if not sighting is Dictionary:
			continue
		var kind := StringName(sighting.get("kind", &""))
		var definition: Dictionary = kinds.get(kind, {})
		if kind == &"" or bool(definition.get("hidden", false)):
			continue
		if not self_id.is_empty() and str(sighting.get("id", "")) == self_id:
			continue
		var offset: Vector2 = sighting.get("pos", from) - from
		var distance := offset.length()
		if distance > radius:
			continue
		if bool(definition.get("density", true)):
			counts[kind] = int(counts.get(kind, 0)) + 1
		var section := str(definition.get("section", "close_by"))
		var reach := float(definition.get("reach", CLOSE_TILES))
		if bool(definition.get("notable", false)) and distance <= reach * TILE:
			var in_section: Array = close.get(section, [])
			in_section.append({"distance": distance, "kind": kind, "sighting": sighting, "offset": offset})
			close[section] = in_section
	var density := {}
	for kind: StringName in _capped_kinds(counts, kinds):
		density[label_for(kind, kinds)] = density_word(kind, int(counts[kind]), kinds)
	var summary := {"radius_tiles": RADIUS_TILES, "density": density}
	for section: String in SECTIONS:
		var entries: Array[Dictionary] = []
		entries.assign(close.get(section, []))
		var nearest := _nearest_notable(entries, kinds, int(SECTIONS[section]))
		if not nearest.is_empty():
			summary[section] = nearest
	return summary

# True when a summary says nothing beyond its radius (no density words and no listed things).
static func is_blank(summary: Dictionary) -> bool:
	for key: Variant in summary:
		if key == "radius_tiles":
			continue
		if not (summary[key] is Dictionary or summary[key] is Array) or not summary[key].is_empty():
			return false
	return true

static func label_for(kind: StringName, kinds: Dictionary = KINDS) -> String:
	var definition: Dictionary = kinds.get(kind, {})
	return str(definition.get("label", str(kind).replace("_", " ")))

# Count to word using the kind's cuts. An unknown kind uses the generic words so it still shows up.
static func density_word(kind: StringName, count: int, kinds: Dictionary = KINDS) -> String:
	var definition: Dictionary = kinds.get(kind, {})
	var words: Array = definition.get("words", DEFAULT_WORDS)
	var cuts: Array = definition.get("cuts", DEFAULT_CUTS)
	var index := 0
	for cut: Variant in cuts:
		if count >= int(cut):
			index += 1
	return str(words[mini(index, words.size() - 1)])

# "north, adjacent" style place word. Offsets are in world space with y growing downward.
static func where(offset: Vector2) -> String:
	var distance := offset.length()
	var band := "adjacent" if distance <= ADJACENT_TILES * TILE else "close"
	if distance > CLOSE_TILES * TILE:
		band = "farther off"
	if distance < 1.0:
		return "right here"
	var sector := int(roundi(fposmod(offset.angle(), TAU) / (TAU / 8.0))) % 8
	return "%s, %s" % [COMPASS[sector], band]

# Short factual sentences a prompt can pick from to give a thought something fresh to center on.
static func facts(summary: Dictionary) -> Array[String]:
	var facts: Array[String] = []
	var density: Dictionary = summary.get("density", {})
	for label: Variant in density:
		var word := str(density[label])
		facts.append("%s around you: %s" % [label, word])
	for item: Variant in summary.get("close_by", []):
		if item is Dictionary:
			facts.append("close by: %s (%s)" % [item.get("what", "something"), item.get("where", "")])
	for item: Variant in summary.get("neighbours", []):
		if item is Dictionary:
			facts.append("a neighbour: %s (%s)" % [item.get("what", "someone"), item.get("where", "")])
	for item: Variant in summary.get("recent_signs", []):
		if item is Dictionary:
			facts.append("a recent sign: %s (%s)" % [item.get("what", "something"), item.get("where", "")])
	if summary.has("sky_change"):
		facts.append("the sky: %s" % str(summary.sky_change))
	return facts

# Keeps the most present kinds when there are too many, so a brand-new kind with real presence is
# never crowded out by table order. The survivors keep the stable display order.
static func _capped_kinds(counts: Dictionary, kinds: Dictionary) -> Array[StringName]:
	var ordered := _ordered_kinds(counts, kinds)
	if ordered.size() <= MAX_DENSITY_KINDS:
		return ordered
	var by_presence := ordered.duplicate()
	by_presence.sort_custom(func(a: StringName, b: StringName) -> bool:
		if counts[a] != counts[b]:
			return counts[a] > counts[b]
		return ordered.find(a) < ordered.find(b))
	var keep := by_presence.slice(0, MAX_DENSITY_KINDS)
	var result: Array[StringName] = []
	for kind in ordered:
		if kind in keep:
			result.append(kind)
	return result

static func _ordered_kinds(counts: Dictionary, kinds: Dictionary) -> Array[StringName]:
	# Tuned kinds keep the KINDS order so the output is stable and the important ones lead.
	var ordered: Array[StringName] = []
	for kind: StringName in kinds:
		if counts.has(kind):
			ordered.append(kind)
	var extra: Array[String] = []
	for kind: StringName in counts:
		if not kinds.has(kind):
			extra.append(str(kind))
	extra.sort()
	for kind in extra:
		ordered.append(StringName(kind))
	return ordered

static func _nearest_notable(close: Array[Dictionary], kinds: Dictionary,
		limit := MAX_CLOSE) -> Array[Dictionary]:
	close.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if not is_equal_approx(a.distance, b.distance):
			return a.distance < b.distance
		return str(a.sighting.get("name", a.kind)) < str(b.sighting.get("name", b.kind)))
	var listed: Array[Dictionary] = []
	var seen := {}
	for entry: Dictionary in close:
		var sighting: Dictionary = entry.sighting
		var what := str(sighting.get("name", label_for(entry.kind, kinds)))
		var state := str(sighting.get("state", ""))
		if not state.is_empty():
			what += " (%s)" % state
		var place := where(entry.offset)
		if seen.has(what):
			continue  # Nearest first, so only the closest of each named thing is listed.
		seen[what] = true
		listed.append({"what": what, "where": place})
		if listed.size() >= limit:
			break
	return listed
