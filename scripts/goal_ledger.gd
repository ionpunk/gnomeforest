extends RefCounted

## Data-driven goal ledger: loads goals and actions from JSON, validates the schema,
## filters a short eligible list per resident, and checks a proposed goal or step against
## the current world. It never chooses for a resident. See docs/knowledge/goal-ledger.md.
##
## Pure data and pure functions: it does not touch the scene tree, `world.gd`, saves or the
## model prompt. The caller passes a plain Dictionary "context" (documented in the note).

const SCHEMA_VERSION := 1
const DAY := 1440
const VOCABULARY_FILE := "vocabulary.json"
const ID_PATTERN := "^[a-z][a-z0-9_]*(\\.[a-z0-9_]+)+$"
const DEFAULT_VOCABULARY := {
	"needs": ["hunger", "thirst", "fatigue", "wanderlust", "social"],
	"weather": ["clear", "mist", "drizzle", "rain"],
	"traits": ["Chattiness", "Openness", "Conscientiousness", "Extraversion", "Agreeableness", "Neuroticism"],
	"categories": []
}
const CONDITION_FIELDS := {
	"need": ["need", "min", "max", "if_missing"],
	"trait": ["trait", "min", "max"],
	"item": ["item", "min", "max"],
	"at_place": ["place"],
	"place_exists": ["place"],
	"time": ["from_hour", "to_hour"],
	"weather": ["in", "not_in"],
	"fact": ["key", "equals", "min", "max"],
	"resident": ["species", "ids"],
	"any": ["of"],
	"not": ["condition"]
}
const EFFECT_FIELDS := {
	"need": ["need", "delta"],
	"item_add": ["item", "count"],
	"item_remove": ["item", "count"],
	"fact": ["key", "value"],
	"bond": ["delta"]
}
const GOAL_KEYS := ["id", "label", "description", "category", "tags", "who", "preconditions", "drives",
	"steps", "cooldown_minutes", "daily_limit", "weight", "effects", "trait_bias", "owner"]
const ACTION_KEYS := ["id", "label", "place", "minutes", "legacy_action", "preconditions",
	"requires_items", "effects"]
const FILE_KEYS := ["schema_version", "pack", "actions", "goals"]
const DEFAULT_SHORTLIST := 8
const DEFAULT_PER_CATEGORY := 3

var goals: Dictionary = {}
var actions: Dictionary = {}
var vocabulary: Dictionary = DEFAULT_VOCABULARY.duplicate(true)
var errors: Array[String] = []
var file_count := 0

var _by_category: Dictionary = {}
var _by_tag: Dictionary = {}
var _by_place: Dictionary = {}
var _by_need: Dictionary = {}
var _by_species: Dictionary = {}
var _by_resident: Dictionary = {}
var _unrestricted: Array[String] = []
var _id_regex := RegEx.new()
var _known_places: Array = []
var _known_items: Array = []

# --- Loading ------------------------------------------------------------------------------

## Loads every *.json under `directory` (recursive, sorted) and `vocabulary.json` at its root.
## Options: known_places: Array, known_items: Array (when non-empty, unknown references are errors).
func load_directory(directory: String, options: Dictionary = {}) -> bool:
	var sources: Dictionary = {}
	for path: String in _json_files(directory):
		var file := FileAccess.open(path, FileAccess.READ)
		if file == null:
			errors.append("%s: cannot open file" % path)
			continue
		sources[path] = file.get_as_text()
	return load_sources(sources, options)

## Loads from {path: json_text}. Used by load_directory, tests and mod tooling. Replaces prior content.
func load_sources(sources: Dictionary, options: Dictionary = {}) -> bool:
	goals.clear()
	actions.clear()
	errors.clear()
	file_count = 0
	vocabulary = DEFAULT_VOCABULARY.duplicate(true)
	_known_places = options.get("known_places", [])
	_known_items = options.get("known_items", [])
	_id_regex.compile(ID_PATTERN)
	var paths: Array = sources.keys()
	paths.sort()
	for path: String in paths:
		if path.get_file() == VOCABULARY_FILE:
			_ingest_vocabulary(path, str(sources[path]))
	var raw_goals: Array[Array] = []
	for path: String in paths:
		if path.get_file() == VOCABULARY_FILE:
			continue
		file_count += 1
		var parsed: Variant = _parse(path, str(sources[path]))
		if not parsed is Dictionary:
			continue
		var data: Dictionary = parsed
		_check_keys(data, FILE_KEYS, path, "file")
		if data.has("schema_version") and not _is_int(data["schema_version"]):
			errors.append("%s: schema_version must be an integer" % path)
		elif int(data.get("schema_version", SCHEMA_VERSION)) > SCHEMA_VERSION:
			errors.append("%s: schema_version %s is newer than this build supports (%d)" % [
				path, str(data["schema_version"]), SCHEMA_VERSION])
			continue
		for i in _array_of(data.get("actions", []), path, "actions").size():
			_ingest_action(path, i, data["actions"][i])
		var goal_list: Array = _array_of(data.get("goals", []), path, "goals")
		for i in goal_list.size():
			raw_goals.append([path, i, goal_list[i]])
	for entry: Array in raw_goals:
		_ingest_goal(str(entry[0]), int(entry[1]), entry[2])
	_build_indexes()
	return errors.is_empty()

func _json_files(directory: String) -> Array[String]:
	var found: Array[String] = []
	var dir := DirAccess.open(directory)
	if dir == null:
		errors.append("%s: cannot open goal directory" % directory)
		return found
	var entries: PackedStringArray = []
	for name in dir.get_files():
		entries.append(name)
	for name in dir.get_directories():
		entries.append(name + "/")
	entries.sort()
	for name: String in entries:
		if name.ends_with("/"):
			found.append_array(_json_files(directory.path_join(name.trim_suffix("/"))))
		elif name.ends_with(".json"):
			found.append(directory.path_join(name))
	return found

func _parse(path: String, text: String) -> Variant:
	var json := JSON.new()
	if json.parse(text) != OK:
		errors.append("%s: invalid JSON at line %d: %s" % [path, json.get_error_line(), json.get_error_message()])
		return null
	if not json.data is Dictionary:
		errors.append("%s: top level must be an object" % path)
		return null
	return json.data

func _ingest_vocabulary(path: String, text: String) -> void:
	var parsed: Variant = _parse(path, text)
	if not parsed is Dictionary:
		return
	var data: Dictionary = parsed
	_check_keys(data, ["needs", "weather", "traits", "categories"], path, "vocabulary")
	for key: String in ["needs", "weather", "traits", "categories"]:
		if not data.has(key):
			continue
		var list: Variant = data[key]
		var clean: Array = []
		if list is Array:
			for entry: Variant in list:
				if entry is String and not (entry as String).is_empty():
					clean.append(entry)
				else:
					errors.append("%s: vocabulary.%s entries must be non-empty strings" % [path, key])
		else:
			errors.append("%s: vocabulary.%s must be an array" % [path, key])
		vocabulary[key] = clean

func _ingest_action(path: String, index: int, raw: Variant) -> void:
	var where := "%s: actions[%d]" % [path, index]
	if not raw is Dictionary:
		errors.append("%s: must be an object" % where)
		return
	var data: Dictionary = raw
	var id := str(data.get("id", ""))
	where += " (%s)" % id
	var before := errors.size()
	_check_keys(data, ACTION_KEYS, where, "action")
	_check_id(id, where)
	if actions.has(id):
		errors.append("%s: duplicate action id (also defined in %s)" % [where, actions[id].get("_source", "?")])
	_require_string(data, "label", where)
	_require_string(data, "place", where)
	if data.has("place") and data["place"] is String and not _known_places.is_empty() \
			and not _known_places.has(data["place"]):
		errors.append("%s: unknown place '%s'" % [where, data["place"]])
	if data.has("minutes") and (not _is_int(data["minutes"]) or int(data["minutes"]) <= 0):
		errors.append("%s: minutes must be a positive integer" % where)
	if data.has("legacy_action") and not data["legacy_action"] is String:
		errors.append("%s: legacy_action must be a string" % where)
	_check_conditions(data.get("preconditions", []), where + ".preconditions")
	_check_effects(data.get("effects", []), where + ".effects")
	var items: Variant = data.get("requires_items", {})
	if not items is Dictionary:
		errors.append("%s: requires_items must be an object of item id to count" % where)
	else:
		for item: Variant in (items as Dictionary):
			if not _is_int((items as Dictionary)[item]) or int((items as Dictionary)[item]) < 1:
				errors.append("%s: requires_items.%s must be an integer of at least 1" % [where, str(item)])
			_check_item_known(str(item), where)
	if errors.size() == before and not actions.has(id):
		var clean: Dictionary = data.duplicate(true)
		clean["_source"] = path
		actions[id] = clean

func _ingest_goal(path: String, index: int, raw: Variant) -> void:
	var where := "%s: goals[%d]" % [path, index]
	if not raw is Dictionary:
		errors.append("%s: must be an object" % where)
		return
	var data: Dictionary = raw
	var id := str(data.get("id", ""))
	where += " (%s)" % id
	var before := errors.size()
	_check_keys(data, GOAL_KEYS, where, "goal")
	_check_id(id, where)
	if goals.has(id):
		errors.append("%s: duplicate goal id (also defined in %s)" % [where, goals[id].get("_source", "?")])
	_require_string(data, "label", where)
	_require_string(data, "category", where)
	var categories: Array = vocabulary.get("categories", [])
	if data.get("category") is String and not categories.is_empty() and not categories.has(data["category"]):
		errors.append("%s: category '%s' is not in the vocabulary" % [where, data["category"]])
	var tags: Variant = data.get("tags", [])
	if not tags is Array:
		errors.append("%s: tags must be an array of strings" % where)
	else:
		for tag: Variant in tags:
			if not tag is String or (tag as String).is_empty():
				errors.append("%s: tags must be non-empty strings" % where)
	for key: String in ["cooldown_minutes", "daily_limit"]:
		if data.has(key) and (not _is_int(data[key]) or int(data[key]) < 0):
			errors.append("%s: %s must be an integer of at least 0" % [where, key])
	if data.has("weight") and not _is_number(data["weight"]):
		errors.append("%s: weight must be a number" % where)
	_check_conditions(data.get("preconditions", []), where + ".preconditions")
	_check_drives(data.get("drives", []), where + ".drives")
	_check_trait_bias(data.get("trait_bias", {}), where + ".trait_bias")
	_check_effects(data.get("effects", []), where + ".effects")
	var who: Variant = data.get("who", {})
	if not who is Dictionary:
		errors.append("%s: who must be an object with species and/or ids arrays" % where)
	else:
		_check_keys(who, ["species", "ids"], where + ".who", "who")
	if data.has("owner") and (not data["owner"] is String or (data["owner"] as String).is_empty()):
		errors.append("%s: owner must be a non-empty resident id" % where)
	var steps: Variant = data.get("steps")
	if not steps is Array or (steps as Array).is_empty():
		errors.append("%s: steps must be a non-empty array" % where)
	else:
		var required := 0
		for s in (steps as Array).size():
			var step: Variant = (steps as Array)[s]
			var swhere := "%s.steps[%d]" % [where, s]
			if not step is Dictionary:
				errors.append("%s: must be an object with an action id" % swhere)
				continue
			_check_keys(step, ["action", "optional", "repeat"], swhere, "step")
			var action_id := str((step as Dictionary).get("action", ""))
			if not actions.has(action_id):
				errors.append("%s: unknown action '%s'" % [swhere, action_id])
			if (step as Dictionary).has("repeat") and (not _is_int(step["repeat"]) or int(step["repeat"]) < 1):
				errors.append("%s: repeat must be an integer of at least 1" % swhere)
			if not bool((step as Dictionary).get("optional", false)):
				required += 1
		if required == 0:
			errors.append("%s: at least one step must be non-optional" % where)
	if errors.size() == before and not goals.has(id):
		var clean: Dictionary = data.duplicate(true)
		clean["_source"] = path
		if data.has("owner"):
			# A personal goal is open to its owner only: the owner joins the who.ids list.
			var who_ids: Array = (clean.get("who", {}) as Dictionary).get("ids", []).duplicate()
			if not who_ids.has(data["owner"]):
				who_ids.append(data["owner"])
			var merged: Dictionary = (clean.get("who", {}) as Dictionary).duplicate()
			merged["ids"] = who_ids
			clean["who"] = merged
		goals[id] = clean

func _check_id(id: String, where: String) -> void:
	if not _id_regex.search(id):
		errors.append("%s: id must look like 'namespace.name' in lowercase letters, digits and underscores" % where)

func _check_keys(data: Dictionary, allowed: Array, where: String, kind: String) -> void:
	for key: Variant in data:
		var name := str(key)
		if name.begins_with("_") or name.begins_with("x_") or name == "meta":
			continue  # comments and mod extensions
		if not allowed.has(name):
			errors.append("%s: unknown %s key '%s' (allowed: %s)" % [where, kind, name, ", ".join(allowed)])

func _require_string(data: Dictionary, key: String, where: String) -> void:
	if not data.get(key) is String or (data[key] as String).is_empty():
		errors.append("%s: %s must be a non-empty string" % [where, key])

func _array_of(value: Variant, path: String, key: String) -> Array:
	if value is Array:
		return value
	errors.append("%s: %s must be an array" % [path, key])
	return []

func _check_item_known(item: String, where: String) -> void:
	if not _known_items.is_empty() and not _known_items.has(item):
		errors.append("%s: unknown item '%s'" % [where, item])

func _check_conditions(value: Variant, where: String) -> void:
	if not value is Array:
		errors.append("%s: must be an array of conditions" % where)
		return
	for i in (value as Array).size():
		_check_condition((value as Array)[i], "%s[%d]" % [where, i])

func _check_condition(cond: Variant, where: String) -> void:
	if not cond is Dictionary:
		errors.append("%s: condition must be an object" % where)
		return
	var type := str((cond as Dictionary).get("type", ""))
	if not CONDITION_FIELDS.has(type):
		errors.append("%s: unknown condition type '%s' (known: %s)" % [where, type, ", ".join(CONDITION_FIELDS.keys())])
		return
	var c: Dictionary = cond
	var allowed: Array = ["type"] + (CONDITION_FIELDS[type] as Array)
	_check_keys(c, allowed, where, "condition")
	match type:
		"need":
			_check_name(c.get("need"), vocabulary["needs"], "need", where)
			_check_bounds(c, where, false)
			if c.has("if_missing") and not ["ignore", "fail"].has(c["if_missing"]):
				errors.append("%s: if_missing must be 'ignore' or 'fail'" % where)
		"trait":
			_check_name(c.get("trait"), vocabulary["traits"], "trait", where)
			_check_bounds(c, where, true)
		"item":
			if not c.get("item") is String:
				errors.append("%s: item must be a string" % where)
			else:
				_check_item_known(c["item"], where)
			_check_bounds(c, where, false)
		"at_place", "place_exists":
			if not c.get("place") is String:
				errors.append("%s: place must be a string" % where)
			elif not _known_places.is_empty() and not _known_places.has(c["place"]):
				errors.append("%s: unknown place '%s'" % [where, c["place"]])
		"time":
			for key: String in ["from_hour", "to_hour"]:
				if not _is_number(c.get(key)) or float(c[key]) < 0.0 or float(c[key]) > 24.0:
					errors.append("%s: %s must be a number from 0 to 24" % [where, key])
		"weather":
			if not (c.has("in") or c.has("not_in")):
				errors.append("%s: weather needs 'in' or 'not_in'" % where)
			for key: String in ["in", "not_in"]:
				if c.has(key):
					if not c[key] is Array:
						errors.append("%s: %s must be an array" % [where, key])
					else:
						for w: Variant in c[key]:
							_check_name(w, vocabulary["weather"], "weather", where)
		"fact":
			if not c.get("key") is String:
				errors.append("%s: key must be a string" % where)
			if not (c.has("equals") or c.has("min") or c.has("max")):
				errors.append("%s: fact needs equals, min or max" % where)
		"resident":
			if not (c.has("species") or c.has("ids")):
				errors.append("%s: resident needs species or ids" % where)
		"any":
			_check_conditions(c.get("of", null), where + ".of")
		"not":
			_check_condition(c.get("condition"), where + ".condition")

func _check_name(value: Variant, allowed: Array, kind: String, where: String) -> void:
	if not value is String:
		errors.append("%s: %s must be a string" % [where, kind])
	elif not allowed.has(value):
		errors.append("%s: unknown %s '%s' (vocabulary: %s)" % [where, kind, value, ", ".join(allowed)])

func _check_bounds(c: Dictionary, where: String, integer_trait: bool) -> void:
	if not (c.has("min") or c.has("max")):
		if c.get("type") != "item":
			errors.append("%s: needs min and/or max" % where)
	for key: String in ["min", "max"]:
		if c.has(key):
			if not _is_number(c[key]):
				errors.append("%s: %s must be a number" % [where, key])
			elif integer_trait and (not _is_int(c[key]) or int(c[key]) < 1 or int(c[key]) > 5):
				errors.append("%s: trait %s must be an integer from 1 to 5" % [where, key])

func _check_drives(value: Variant, where: String) -> void:
	if not value is Array:
		errors.append("%s: must be an array of drives" % where)
		return
	for i in (value as Array).size():
		var drive: Variant = (value as Array)[i]
		var dwhere := "%s[%d]" % [where, i]
		if not drive is Dictionary or not ["need", "time", "weather"].has((drive as Dictionary).get("type")):
			errors.append("%s: drive type must be one of need, time, weather (trait influence goes in trait_bias)" % dwhere)
			continue
		var d: Dictionary = drive
		if d.has("weight") and not _is_number(d["weight"]):
			errors.append("%s: weight must be a number" % dwhere)
		var inner: Dictionary = d.duplicate()
		inner.erase("weight")
		if d["type"] == "need":
			# A drive scores pressure; bounds are not required.
			var name_key: String = d["type"]
			_check_name(d.get(name_key), vocabulary["needs"], name_key, dwhere)
			for key: Variant in d:
				if not ["type", name_key, "weight"].has(key) and not str(key).begins_with("_"):
					errors.append("%s: unknown drive key '%s'" % [dwhere, str(key)])
		else:
			_check_condition(inner, dwhere)

## trait_bias: {"Extraversion": 1.0, "Neuroticism": -0.5}. Signed weight per trait; the score
## moves by weight * (rating - 3) / 2, so a 5/5 trait adds the full weight and 1/5 subtracts it.
func _check_trait_bias(value: Variant, where: String) -> void:
	if not value is Dictionary:
		errors.append("%s: must be an object of trait name to signed weight" % where)
		return
	for key: Variant in (value as Dictionary):
		_check_name(key, vocabulary["traits"], "trait", where)
		var weight: Variant = (value as Dictionary)[key]
		if not _is_number(weight) or absf(float(weight)) > 5.0:
			errors.append("%s.%s: weight must be a number from -5 to 5" % [where, str(key)])

func _check_effects(value: Variant, where: String) -> void:
	if not value is Array:
		errors.append("%s: must be an array of effects" % where)
		return
	for i in (value as Array).size():
		var effect: Variant = (value as Array)[i]
		var ewhere := "%s[%d]" % [where, i]
		if not effect is Dictionary or not EFFECT_FIELDS.has((effect as Dictionary).get("type", "")):
			errors.append("%s: unknown effect type (known: %s)" % [ewhere, ", ".join(EFFECT_FIELDS.keys())])
			continue
		var e: Dictionary = effect
		_check_keys(e, ["type"] + (EFFECT_FIELDS[e["type"]] as Array), ewhere, "effect")
		match e["type"]:
			"need":
				_check_name(e.get("need"), vocabulary["needs"], "need", ewhere)
				if not _is_number(e.get("delta")):
					errors.append("%s: delta must be a number" % ewhere)
			"item_add", "item_remove":
				if not e.get("item") is String:
					errors.append("%s: item must be a string" % ewhere)
				else:
					_check_item_known(e["item"], ewhere)
				if e.has("count") and (not _is_int(e["count"]) or int(e["count"]) < 1):
					errors.append("%s: count must be an integer of at least 1" % ewhere)
			"fact":
				if not e.get("key") is String:
					errors.append("%s: key must be a string" % ewhere)
			"bond":
				if not _is_number(e.get("delta")):
					errors.append("%s: delta must be a number" % ewhere)

func _is_number(value: Variant) -> bool:
	return typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT

func _is_int(value: Variant) -> bool:
	return typeof(value) == TYPE_INT or (typeof(value) == TYPE_FLOAT and is_equal_approx(value, roundf(value)))

# --- Indexes ------------------------------------------------------------------------------

func _build_indexes() -> void:
	_by_category.clear()
	_by_tag.clear()
	_by_place.clear()
	_by_need.clear()
	_by_species.clear()
	_by_resident.clear()
	_unrestricted.clear()
	var ids: Array = goals.keys()
	ids.sort()
	for id: String in ids:
		var goal: Dictionary = goals[id]
		_index(_by_category, str(goal["category"]), id)
		for tag: Variant in goal.get("tags", []):
			_index(_by_tag, str(tag), id)
		for step: Dictionary in goal["steps"]:
			_index(_by_place, str(actions[step["action"]]["place"]), id)
		for drive: Dictionary in goal.get("drives", []):
			if drive["type"] == "need":
				_index(_by_need, str(drive["need"]), id)
		for cond: Dictionary in goal.get("preconditions", []):
			if cond["type"] == "need":
				_index(_by_need, str(cond["need"]), id)
		var who: Dictionary = goal.get("who", {})
		if who.is_empty():
			_unrestricted.append(id)
		else:
			for species: Variant in who.get("species", []):
				_index(_by_species, str(species), id)
			for resident_id: Variant in who.get("ids", []):
				_index(_by_resident, str(resident_id), id)

func _index(index: Dictionary, key: String, id: String) -> void:
	if not index.has(key):
		index[key] = []
	if not (index[key] as Array).has(id):
		(index[key] as Array).append(id)

func goal_count() -> int:
	return goals.size()

func goals_with_tag(tag: String) -> Array:
	return (_by_tag.get(tag, []) as Array).duplicate()

func goals_at_place(place: String) -> Array:
	return (_by_place.get(place, []) as Array).duplicate()

func goals_for_need(need: String) -> Array:
	return (_by_need.get(need, []) as Array).duplicate()

func goals_in_category(category: String) -> Array:
	return (_by_category.get(category, []) as Array).duplicate()

# --- Eligibility ---------------------------------------------------------------------------

## Returns a small, deterministic list of goals this resident may be offered now.
## Each entry: {id, label, category, score, next_steps: [action ids], trait_bias}. trait_bias is a
## context hint for the model; the score only orders the shortlist.
## options: limit (default 8), per_category (default 3), tags/place/need (restrict the candidate pool).
## This only filters and orders; the model still picks, and validate_proposal rechecks.
func shortlist(ctx: Dictionary, options: Dictionary = {}) -> Array[Dictionary]:
	var limit: int = int(options.get("limit", DEFAULT_SHORTLIST))
	var per_category: int = int(options.get("per_category", DEFAULT_PER_CATEGORY))
	var scored: Array[Dictionary] = []
	for id: String in _candidate_ids(ctx, options):
		var goal: Dictionary = goals[id]
		if not _goal_check(goal, ctx, []).is_empty():
			continue
		var steps := _eligible_steps(goal, [], ctx)
		if steps.is_empty():
			continue
		scored.append({"id": id, "label": goal["label"], "category": goal["category"],
			"score": _score(goal, ctx), "next_steps": steps,
			"trait_bias": goal.get("trait_bias", {})})
	scored.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if not is_equal_approx(float(a["score"]), float(b["score"])):
			return float(a["score"]) > float(b["score"])
		return str(a["id"]) < str(b["id"]))
	var result: Array[Dictionary] = []
	var per: Dictionary = {}
	for entry: Dictionary in scored:
		var category := str(entry["category"])
		if int(per.get(category, 0)) >= per_category:
			continue
		per[category] = int(per.get(category, 0)) + 1
		result.append(entry)
		if result.size() >= limit:
			break
	return result

func _candidate_ids(ctx: Dictionary, options: Dictionary) -> Array[String]:
	var pool: Dictionary = {}
	var focused := false
	for tag: Variant in options.get("tags", []):
		focused = true
		for id: String in _by_tag.get(str(tag), []):
			pool[id] = true
	if options.has("place"):
		focused = true
		for id: String in _by_place.get(str(options["place"]), []):
			pool[id] = true
	if options.has("need"):
		focused = true
		for id: String in _by_need.get(str(options["need"]), []):
			pool[id] = true
	var allowed: Dictionary = {}
	for id: String in _unrestricted:
		allowed[id] = true
	for id: String in _by_species.get(str(ctx.get("species", "")), []):
		allowed[id] = true
	for id: String in _by_resident.get(str(ctx.get("resident_id", "")), []):
		allowed[id] = true
	var out: Array[String] = []
	var source: Array = pool.keys() if focused else allowed.keys()
	for id: String in source:
		if allowed.has(id):
			out.append(id)
	return out

## Goal-level gate: who, preconditions, cooldown, daily limit. Returns {} when it passes.
func _goal_check(goal: Dictionary, ctx: Dictionary, _done: Array) -> Dictionary:
	var who: Dictionary = goal.get("who", {})
	if not who.is_empty() and not _who_matches(who, ctx):
		return _fail("who", "this goal is not open to this resident")
	for cond: Dictionary in goal.get("preconditions", []):
		var failure := _check(cond, ctx)
		if not failure.is_empty():
			return failure
	var cooldown := int(goal.get("cooldown_minutes", 0))
	var last_done: Dictionary = ctx.get("last_done", {})
	if cooldown > 0 and last_done.has(goal["id"]) and int(ctx.get("minute", 0)) - int(last_done[goal["id"]]) < cooldown:
		return _fail("cooldown", "done too recently (cooldown %d minutes)" % cooldown)
	var daily := int(goal.get("daily_limit", 0))
	var done_today: Dictionary = ctx.get("done_today", {})
	if daily > 0 and int(done_today.get(goal["id"], 0)) >= daily:
		return _fail("daily_limit", "already done %d time(s) today" % daily)
	return {}

func _who_matches(who: Dictionary, ctx: Dictionary) -> bool:
	var species: Array = who.get("species", [])
	var ids: Array = who.get("ids", [])
	return species.has(ctx.get("species", "")) or ids.has(ctx.get("resident_id", ""))

## Steps this resident could take next: the first unfinished required step plus any optional steps
## before it, each filtered by its own action preconditions, place, items and capacity.
func _eligible_steps(goal: Dictionary, done: Array, ctx: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for action_id: String in _next_steps(goal, done):
		if _action_check(actions[action_id], ctx).is_empty():
			out.append(action_id)
	return out

func _next_steps(goal: Dictionary, done: Array) -> Array[String]:
	var pending: Array[String] = []
	for step: Dictionary in goal["steps"]:
		var action_id := str(step["action"])
		var times := 0
		for entry: Variant in done:
			if entry == action_id:
				times += 1
		if times >= int(step.get("repeat", 1)):
			continue
		pending.append(action_id)
		if not bool(step.get("optional", false)):
			return pending
	return pending  # required steps are done; leftover optional steps may still be offered

func _action_check(action: Dictionary, ctx: Dictionary) -> Dictionary:
	var places: Array = ctx.get("places", [])
	if not places.is_empty() and not places.has(action["place"]):
		return _fail("place_missing", "the place '%s' is not available" % action["place"])
	var inventory: Dictionary = ctx.get("inventory", {})
	var required: Dictionary = action.get("requires_items", {})
	for item: Variant in required:
		if int(inventory.get(item, 0)) < int(required[item]):
			return _fail("item_missing", "needs %d %s" % [int(required[item]), str(item)])
	for cond: Dictionary in action.get("preconditions", []):
		var failure := _check(cond, ctx)
		if not failure.is_empty():
			return failure
	for effect: Dictionary in action.get("effects", []):
		if effect["type"] == "item_add" and not _can_add(ctx, str(effect["item"]), int(effect.get("count", 1))):
			return _fail("inventory_full", "no room to carry %s" % str(effect["item"]))
	return {}

func _can_add(ctx: Dictionary, item: String, count: int) -> bool:
	var inventory: Dictionary = ctx.get("inventory", {})
	var limits: Dictionary = ctx.get("item_limits", {})
	var held := int(inventory.get(item, 0))
	if held + count > int(limits.get(item, 99)):
		return false
	var slots := int(ctx.get("inventory_slots", 2))
	var used := 0
	for key: Variant in inventory:
		if int(inventory[key]) > 0:
			used += 1
	return held > 0 or used < slots

func _score(goal: Dictionary, ctx: Dictionary) -> float:
	var score := float(goal.get("weight", 1.0))
	var traits: Dictionary = ctx.get("traits", {})
	var needs: Dictionary = ctx.get("needs", {})
	for drive: Dictionary in goal.get("drives", []):
		var weight := float(drive.get("weight", 1.0))
		match drive["type"]:
			"need":
				if needs.has(drive["need"]):
					score += weight * clampf(float(needs[drive["need"]]) / 100.0, 0.0, 1.0)
			_:
				if _check(drive, ctx).is_empty():
					score += weight
	var bias: Dictionary = goal.get("trait_bias", {})
	for trait_name: Variant in bias:
		if traits.has(trait_name):
			score += float(bias[trait_name]) * (float(traits[trait_name]) - 3.0) / 2.0
	return score

# --- Conditions ----------------------------------------------------------------------------

func _fail(code: String, reason: String) -> Dictionary:
	return {"code": code, "reason": reason}

## Returns {} when the condition holds, otherwise {code, reason}.
func _check(cond: Dictionary, ctx: Dictionary) -> Dictionary:
	match str(cond["type"]):
		"need":
			var needs: Dictionary = ctx.get("needs", {})
			if not needs.has(cond["need"]):
				if str(cond.get("if_missing", "ignore")) == "fail":
					return _fail("need", "need '%s' is not tracked" % cond["need"])
				return {}
			var value := float(needs[cond["need"]])
			if cond.has("min") and value < float(cond["min"]):
				return _fail("need", "%s is %.0f, below the required %.0f" % [cond["need"], value, float(cond["min"])])
			if cond.has("max") and value > float(cond["max"]):
				return _fail("need", "%s is %.0f, above the allowed %.0f" % [cond["need"], value, float(cond["max"])])
		"trait":
			var traits: Dictionary = ctx.get("traits", {})
			if not traits.has(cond["trait"]):
				return _fail("trait", "trait '%s' is unknown for this resident" % cond["trait"])
			var rating := int(traits[cond["trait"]])
			if (cond.has("min") and rating < int(cond["min"])) or (cond.has("max") and rating > int(cond["max"])):
				return _fail("trait", "%s %d/5 is outside the allowed range" % [cond["trait"], rating])
		"item":
			var count := int((ctx.get("inventory", {}) as Dictionary).get(cond["item"], 0))
			if count < int(cond.get("min", 1)) or (cond.has("max") and count > int(cond["max"])):
				return _fail("item", "carrying %d %s, outside the required range" % [count, cond["item"]])
		"at_place":
			if str(ctx.get("at_place", "")) != str(cond["place"]):
				return _fail("at_place", "not at %s" % cond["place"])
		"place_exists":
			var places: Array = ctx.get("places", [])
			if not places.has(cond["place"]):
				return _fail("place_missing", "the place '%s' is not available" % cond["place"])
		"time":
			var hour: float = float(ctx["hour"]) if ctx.has("hour") else posmod(int(ctx.get("minute", 0)), DAY) / 60.0
			var from_hour := float(cond["from_hour"])
			var to_hour := float(cond["to_hour"])
			var inside := (hour >= from_hour and hour < to_hour) if from_hour <= to_hour \
				else (hour >= from_hour or hour < to_hour)
			if not inside:
				return _fail("time", "it is %.1fh, outside %.1f-%.1fh" % [hour, from_hour, to_hour])
		"weather":
			var weather := str(ctx.get("weather", ""))
			if cond.has("in") and not (cond["in"] as Array).has(weather):
				return _fail("weather", "the weather is '%s'" % weather)
			if cond.has("not_in") and (cond["not_in"] as Array).has(weather):
				return _fail("weather", "the weather is '%s'" % weather)
		"fact":
			var facts: Dictionary = ctx.get("facts", {})
			if not facts.has(cond["key"]):
				return _fail("fact", "fact '%s' is not set" % cond["key"])
			var fact: Variant = facts[cond["key"]]
			if cond.has("equals") and fact != cond["equals"]:
				return _fail("fact", "fact '%s' is %s" % [cond["key"], str(fact)])
			if cond.has("min") and (not _is_number(fact) or float(fact) < float(cond["min"])):
				return _fail("fact", "fact '%s' is below %s" % [cond["key"], str(cond["min"])])
			if cond.has("max") and (not _is_number(fact) or float(fact) > float(cond["max"])):
				return _fail("fact", "fact '%s' is above %s" % [cond["key"], str(cond["max"])])
		"resident":
			if not _who_matches(cond, ctx):
				return _fail("resident", "this resident does not qualify")
		"any":
			var last := {}
			for inner: Dictionary in cond["of"]:
				last = _check(inner, ctx)
				if last.is_empty():
					return {}
			return last if not last.is_empty() else _fail("any", "no alternative holds")
		"not":
			if _check(cond["condition"], ctx).is_empty():
				return _fail("not", "a forbidden condition holds")
	return {}

# --- Proposal validation ---------------------------------------------------------------------

## Checks a proposal from the model (untrusted) against the current world. Never substitutes.
## proposal: {"goal": "<id>" or {"id": "<id>"}, "step": "<action id>" (optional), "done": [action ids]}
## Returns {ok, code, reason, goal, step, next_steps}. `next_steps` lists what would be valid
## now, as information only. A missing step validates the goal alone.
func validate_proposal(ctx: Dictionary, proposal: Variant) -> Dictionary:
	if not proposal is Dictionary:
		return _verdict(false, "malformed", "the proposal is not an object")
	var raw_goal: Variant = (proposal as Dictionary).get("goal")
	if raw_goal is Dictionary:
		raw_goal = (raw_goal as Dictionary).get("id")
	if not raw_goal is String:
		return _verdict(false, "malformed", "the proposal has no goal id")
	var goal_id: String = raw_goal
	if not goals.has(goal_id):
		return _verdict(false, "unknown_goal", "'%s' is not in the goal ledger" % goal_id)
	var goal: Dictionary = goals[goal_id]
	var done: Array = []
	var raw_done: Variant = (proposal as Dictionary).get("done", [])
	if raw_done is Array:
		for entry: Variant in raw_done:
			if entry is String:
				done.append(entry)
	elif not raw_done is Dictionary and raw_done != null:
		return _verdict(false, "malformed", "done must be an array of action ids", goal_id)
	var failure := _goal_check(goal, ctx, done)
	if not failure.is_empty():
		return _verdict(false, "goal_" + str(failure["code"]), str(failure["reason"]), goal_id)
	var next := _next_steps(goal, done)
	if next.is_empty():
		return _verdict(false, "goal_complete", "every step of this goal is already done", goal_id)
	var valid_next: Array[String] = []
	for action_id: String in next:
		if _action_check(actions[action_id], ctx).is_empty():
			valid_next.append(action_id)
	var raw_step: Variant = (proposal as Dictionary).get("step")
	if raw_step == null or (raw_step is String and (raw_step as String).is_empty()):
		if valid_next.is_empty():
			var blocked := _action_check(actions[next[0]], ctx)
			return _verdict(false, "step_" + str(blocked["code"]), str(blocked["reason"]), goal_id, "", valid_next)
		return _verdict(true, "ok", "the goal is open to this resident", goal_id, "", valid_next)
	if not raw_step is String:
		return _verdict(false, "malformed", "step must be an action id", goal_id, "", valid_next)
	var step_id: String = raw_step
	if not actions.has(step_id):
		return _verdict(false, "unknown_step", "'%s' is not a known action" % step_id, goal_id, step_id, valid_next)
	var in_goal := false
	for step: Dictionary in goal["steps"]:
		if step["action"] == step_id:
			in_goal = true
	if not in_goal:
		return _verdict(false, "step_not_in_goal", "'%s' is not a step of '%s'" % [step_id, goal_id], goal_id, step_id, valid_next)
	if not next.has(step_id):
		return _verdict(false, "step_out_of_order", "'%s' cannot be done yet or is already finished" % step_id,
			goal_id, step_id, valid_next)
	var step_failure := _action_check(actions[step_id], ctx)
	if not step_failure.is_empty():
		return _verdict(false, "step_" + str(step_failure["code"]), str(step_failure["reason"]),
			goal_id, step_id, valid_next)
	return _verdict(true, "ok", "the step is valid now", goal_id, step_id, valid_next)

func _verdict(ok: bool, code: String, reason: String, goal_id := "", step_id := "",
		next_steps: Array[String] = []) -> Dictionary:
	return {"ok": ok, "code": code, "reason": reason, "goal": goal_id, "step": step_id,
		"next_steps": next_steps}

## Why a goal is or is not on the shortlist. For debugging and the dev panel.
func explain(ctx: Dictionary, goal_id: String) -> Dictionary:
	return validate_proposal(ctx, {"goal": goal_id})

# --- Saves ---------------------------------------------------------------------------------------

## Sanitizes saved goal progress. Absent or malformed input yields an empty state (legacy saves).
## Expected shape: {"schema": 1, "residents": {id: {"goal": id, "done": [action ids], "started": minute}},
## "last_done": {resident id: {goal id: minute}}}. Unknown goal ids from removed packs are kept in
## `dormant` (so re-enabling the pack restores them) and never reach the live state.
func restore_progress(raw: Variant) -> Dictionary:
	var state := {"residents": {}, "last_done": {}, "abandoned": {}, "dormant": []}
	if not raw is Dictionary or not _is_int((raw as Dictionary).get("schema", 0)) \
			or int((raw as Dictionary).get("schema", 0)) > SCHEMA_VERSION:
		return state
	var residents: Variant = (raw as Dictionary).get("residents", {})
	if residents is Dictionary:
		for rid: Variant in residents:
			var entry: Variant = residents[rid]
			if not entry is Dictionary or not (entry as Dictionary).get("goal") is String:
				continue
			var goal_id: String = entry["goal"]
			if not goals.has(goal_id):
				(state["dormant"] as Array).append({"resident": str(rid), "goal": goal_id, "raw": entry})
				continue
			var done: Array = []
			var allowed := _goal_actions(goals[goal_id])
			var saved_done: Variant = (entry as Dictionary).get("done", [])
			if saved_done is Array:
				for step: Variant in saved_done:
					if step is String and allowed.has(step):
						done.append(step)
			# failures and commitment are newer fields; older saves lack them and start at zero.
			state["residents"][str(rid)] = {"goal": goal_id, "done": done,
				"started": int(entry.get("started", 0)) if _is_number(entry.get("started")) else 0,
				"failures": maxi(0, int(entry.get("failures", 0))) if _is_number(entry.get("failures")) else 0,
				"commitment": clampf(float(entry.get("commitment", 0.0)), 0.0, 1.0) \
					if _is_number(entry.get("commitment")) else 0.0}
	var last_done: Variant = (raw as Dictionary).get("last_done", {})
	if last_done is Dictionary:
		for rid: Variant in last_done:
			if not last_done[rid] is Dictionary:
				continue
			var kept := {}
			for goal_id: Variant in last_done[rid]:
				if goals.has(goal_id) and _is_number(last_done[rid][goal_id]):
					kept[goal_id] = int(last_done[rid][goal_id])
			state["last_done"][str(rid)] = kept
	var abandoned: Variant = (raw as Dictionary).get("abandoned", {})
	if abandoned is Dictionary:
		for rid: Variant in abandoned:
			var note: Variant = abandoned[rid]
			if note is Dictionary and note.get("goal") is String and note.get("reason") is String \
					and goals.has(note["goal"]) and _is_number(note.get("minute")):
				state["abandoned"][str(rid)] = {"goal": note["goal"], "reason": note["reason"],
					"minute": int(note["minute"])}
	return state

func progress_for_save(state: Dictionary) -> Dictionary:
	var residents: Dictionary = {}
	for rid: Variant in state.get("residents", {}):
		residents[rid] = (state["residents"][rid] as Dictionary).duplicate(true)
	for entry: Dictionary in state.get("dormant", []):
		residents[entry["resident"]] = (entry["raw"] as Dictionary).duplicate(true)
	return {"schema": SCHEMA_VERSION, "residents": residents,
		"last_done": (state.get("last_done", {}) as Dictionary).duplicate(true),
		"abandoned": (state.get("abandoned", {}) as Dictionary).duplicate(true)}

func _goal_actions(goal: Dictionary) -> Array:
	var out: Array = []
	for step: Dictionary in goal["steps"]:
		out.append(step["action"])
	return out
