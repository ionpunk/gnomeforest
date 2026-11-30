extends SceneTree

const LEDGER := preload("res://scripts/goal_ledger.gd")
const WORLD := preload("res://scripts/world.gd")
const GOALS_DIRECTORY := "res://resources/goals"
const PLACES := ["home", "garden", "berries", "clover", "stump", "post", "brook", "pond_shore", "mine"]
const ITEMS := ["packed_berry", "clover_sprig", "ridge_stone"]

var failed := 0
var checks := 0

func _initialize() -> void:
	await process_frame
	_check_shipped_goals()
	_check_schema_errors()
	_check_shortlist()
	_check_proposals()
	_check_saves()
	_check_scale()
	await _check_legacy_save()
	print("Goal ledger checks: %d passed, %d failed" % [checks - failed, failed])
	quit(1 if failed > 0 else 0)

func _context(overrides: Dictionary = {}) -> Dictionary:
	var ctx := {
		"resident_id": "himp", "species": "gnome",
		"traits": {"Chattiness": 4, "Openness": 4, "Conscientiousness": 5, "Extraversion": 3,
			"Agreeableness": 5, "Neuroticism": 2},
		"needs": {"hunger": 24.0, "fatigue": 30.0, "social": 20.0},
		"inventory": {}, "inventory_slots": 2,
		"item_limits": {"packed_berry": 2, "clover_sprig": 2, "ridge_stone": 2},
		"at_place": "home", "places": PLACES,
		"minute": 10 * 60, "weather": "clear",
		"facts": {"garden.empty_bed": true, "garden.ready_count": 1, "bond.familiar_neighbor": true,
			"forage.berries_available": 4, "mailbox.unread": true},
		"last_done": {}, "done_today": {}
	}
	ctx.merge(overrides, true)
	return ctx

# The six original core goals. Later packs (core/daily.json, people/, animals/) are covered by
# goal_pack_smoke.gd; this file keeps testing the original six with its small place list.
const ORIGINAL_FILES := ["vocabulary.json", "core/foraging.json", "core/garden.json", "core/mail.json",
	"core/mining.json", "core/rest.json", "core/social.json"]

func _shipped() -> Object:
	var ledger: Object = LEDGER.new()
	var sources := {}
	for name: String in ORIGINAL_FILES:
		sources[GOALS_DIRECTORY.path_join(name)] = FileAccess.get_file_as_string(GOALS_DIRECTORY.path_join(name))
	ledger.load_sources(sources, {"known_places": PLACES, "known_items": ITEMS})
	return ledger

func _ids(entries: Array[Dictionary]) -> Array:
	var out: Array = []
	for entry in entries:
		out.append(entry["id"])
	return out

func _score_of(entries: Array[Dictionary], id: String) -> float:
	for entry in entries:
		if entry["id"] == id:
			return float(entry["score"])
	return -99.0

func _check_shipped_goals() -> void:
	var ledger := _shipped()
	var ok: bool = ledger.errors.is_empty()
	check(ok, "the shipped goals load with no schema errors " + str(ledger.errors))
	check(ledger.goal_count() == 6, "six starting goals are loaded from data files")
	for id: String in ["core.tend_garden", "core.mine_stone", "core.forage_berries", "core.rest_by_pond",
			"core.socialize", "core.visit_mailbox"]:
		check(ledger.goals.has(id), "goal %s is defined" % id)
	check(ledger.goals_at_place("garden") == ["core.tend_garden"], "the place index finds garden goals")
	check(ledger.goals_with_tag("water") == ["core.rest_by_pond"], "the tag index finds water goals")
	check(ledger.goals_for_need("fatigue").has("core.rest_by_pond"), "the need index finds fatigue goals")
	check(ledger.vocabulary["needs"].has("thirst"), "the vocabulary file names thirst, fatigue, wanderlust and social need")

func _check_schema_errors() -> void:
	var action := '{"id":"t.act","label":"A","place":"garden","minutes":5}'
	var cases := {
		"bad json": ['{"goals": [', "invalid JSON"],
		"unknown key": ['{"goals":[{"id":"t.g","label":"G","category":"garden","steps":[{"action":"t.act"}],"colour":1}],"actions":[%s]}' % action, "unknown goal key 'colour'"],
		"bad id": ['{"actions":[{"id":"Bad Id","label":"A","place":"garden"}]}', "id must look like"],
		"unknown action": ['{"goals":[{"id":"t.g","label":"G","category":"garden","steps":[{"action":"t.nope"}]}]}', "unknown action 't.nope'"],
		"unknown need": ['{"actions":[%s],"goals":[{"id":"t.g","label":"G","category":"garden","steps":[{"action":"t.act"}],"preconditions":[{"type":"need","need":"boredom","max":5}]}]}' % action, "unknown need 'boredom'"],
		"unknown condition": ['{"actions":[%s],"goals":[{"id":"t.g","label":"G","category":"garden","steps":[{"action":"t.act"}],"preconditions":[{"type":"mood"}]}]}' % action, "unknown condition type 'mood'"],
		"trait range": ['{"actions":[%s],"goals":[{"id":"t.g","label":"G","category":"garden","steps":[{"action":"t.act"}],"preconditions":[{"type":"trait","trait":"Openness","min":7}]}]}' % action, "integer from 1 to 5"],
		"unknown place": ['{"actions":[{"id":"t.act","label":"A","place":"moon"}]}', "unknown place 'moon'"],
		"unknown category": ['{"actions":[%s],"goals":[{"id":"t.g","label":"G","category":"juggling","steps":[{"action":"t.act"}]}]}' % action, "category 'juggling'"],
		"no required step": ['{"actions":[%s],"goals":[{"id":"t.g","label":"G","category":"garden","steps":[{"action":"t.act","optional":true}]}]}' % action, "non-optional"],
		"newer schema": ['{"schema_version":99}', "newer than this build"]
	}
	var vocabulary := '{"categories":["garden"]}'
	for name: String in cases:
		var ledger: Object = LEDGER.new()
		var ok: bool = ledger.load_sources({"res://t/vocabulary.json": vocabulary, "res://t/a.json": cases[name][0]},
			{"known_places": PLACES})
		var joined := "\n".join(ledger.errors)
		check(not ok and joined.contains(cases[name][1]), "schema error caught: %s -> %s" % [name, joined.substr(0, 120)])
		check(ledger.goal_count() == 0, "an invalid goal is not loaded (%s)" % name)
	var duplicate: Object = LEDGER.new()
	var good := '{"actions":[%s],"goals":[{"id":"t.g","label":"G","category":"garden","steps":[{"action":"t.act"}]}]}' % action
	duplicate.load_sources({"res://t/a.json": good, "res://t/b.json": good})
	check("\n".join(duplicate.errors).contains("duplicate goal id") and duplicate.goal_count() == 1,
		"a duplicate id is reported and the first definition wins")
	var partial: Object = LEDGER.new()
	partial.load_sources({"res://t/a.json": good, "res://t/b.json": '{"goals":[{"id":"t.h","label":"H"}]}'})
	check(partial.goal_count() == 1 and not partial.errors.is_empty(),
		"one bad goal does not stop the others from loading, and errors name the file")
	check("\n".join(partial.errors).contains("res://t/b.json"), "errors include the file path")
	var comment: Object = LEDGER.new()
	check(comment.load_sources({"res://t/a.json": '{"_note":"x","actions":[{"id":"t.act","label":"A","place":"garden","x_mod":{"a":1}}]}'}),
		"keys starting with _ or x_ are ignored for comments and mod extensions")

func _check_shortlist() -> void:
	var ledger := _shipped()
	var ids := _ids(ledger.shortlist(_context()))
	check(ids.has("core.tend_garden") and ids.has("core.visit_mailbox") and ids.has("core.socialize")
		and ids.has("core.forage_berries") and ids.has("core.mine_stone") and ids.has("core.rest_by_pond"),
		"a rested gnome at midmorning is offered all six goals " + str(ids))
	ids = _ids(ledger.shortlist(_context({"minute": 23 * 60})))
	check(not ids.has("core.tend_garden") and not ids.has("core.mine_stone") and not ids.has("core.socialize"),
		"night closes the time-windowed goals")
	ids = _ids(ledger.shortlist(_context({"weather": "rain"})))
	check(not ids.has("core.tend_garden") and not ids.has("core.rest_by_pond"), "rain closes garden and pond goals")
	ids = _ids(ledger.shortlist(_context({"species": "rabbit", "resident_id": "pip"})))
	check(not ids.has("core.tend_garden") and not ids.has("core.visit_mailbox") and ids.has("core.socialize"),
		"species restrictions filter goals")
	ids = _ids(ledger.shortlist(_context({"needs": {"hunger": 80.0}})))
	check(not ids.has("core.mine_stone"), "a hungry gnome is not offered mining")
	ids = _ids(ledger.shortlist(_context({"needs": {"fatigue": 30.0}})))
	check(ids.has("core.mine_stone"), "a missing hunger need is tolerated (if_missing defaults to ignore)")
	ids = _ids(ledger.shortlist(_context({"needs": {}, "facts": {}})))
	check(ids.has("core.rest_by_pond") and ids.has("core.socialize") and not ids.has("core.visit_mailbox"),
		"with no needs tracked, need-gated goals stay open and fact-gated goals close")
	ids = _ids(ledger.shortlist(_context({"inventory": {"ridge_stone": 2}})))
	check(not ids.has("core.mine_stone"), "a full stack closes a goal whose action adds that item")
	ids = _ids(ledger.shortlist(_context({"inventory": {"packed_berry": 1, "clover_sprig": 1}})))
	check(not ids.has("core.mine_stone"), "two occupied slots close a goal that would need a third")
	ids = _ids(ledger.shortlist(_context({"last_done": {"core.socialize": 10 * 60 - 10}})))
	check(not ids.has("core.socialize"), "a cooldown closes a goal")
	ids = _ids(ledger.shortlist(_context({"last_done": {"core.socialize": 10 * 60 - 50}})))
	check(ids.has("core.socialize"), "an expired cooldown reopens it")
	ids = _ids(ledger.shortlist(_context({"done_today": {"core.mine_stone": 1}})))
	check(not ids.has("core.mine_stone"), "a daily limit closes a goal")
	ids = _ids(ledger.shortlist(_context({"places": ["home"]})))
	check(ids.is_empty(), "goals whose places are missing are not offered")
	var tired: Array[Dictionary] = ledger.shortlist(_context({"needs": {"hunger": 10.0, "fatigue": 95.0, "social": 0.0}}), {"limit": 3})
	var rested: Array[Dictionary] = ledger.shortlist(_context({"needs": {"hunger": 10.0, "fatigue": 0.0, "social": 0.0}}))
	var tired_all: Array[Dictionary] = ledger.shortlist(_context({"needs": {"hunger": 10.0, "fatigue": 95.0, "social": 0.0}}))
	check(tired.size() == 3, "the shortlist limit applies")
	check(_score_of(tired_all, "core.rest_by_pond") > _score_of(rested, "core.rest_by_pond") + 2.0,
		"fatigue pressure raises the pond goal's score")
	var introvert: Array[Dictionary] = ledger.shortlist(_context({"traits": {"Extraversion": 1, "Chattiness": 1, "Agreeableness": 3, "Neuroticism": 3}}))
	check(_score_of(introvert, "core.socialize") < _score_of(rested, "core.socialize"), "trait_bias lowers a goal for a low-extraversion resident")
	var focused: Array[Dictionary] = ledger.shortlist(_context(), {"tags": ["water"]})
	check(_ids(focused) == ["core.rest_by_pond"], "a tag option narrows the candidate pool")
	var shown: Array[Dictionary] = ledger.shortlist(_context())
	check(shown[0].has("next_steps") and (shown[0]["next_steps"] as Array).size() >= 1, "entries list valid next steps")

func _check_proposals() -> void:
	var ledger := _shipped()
	var ctx := _context()
	var ok: Dictionary = ledger.validate_proposal(ctx, {"goal": "core.tend_garden", "step": "core.tend_plot"})
	check(ok["ok"] and ok["step"] == "core.tend_plot", "a valid goal and first step are accepted")
	ok = ledger.validate_proposal(ctx, {"goal": {"id": "core.tend_garden"}})
	check(ok["ok"] and ok["step"] == "" and (ok["next_steps"] as Array).has("core.tend_plot"),
		"a goal alone is accepted and next steps are informational")
	var cases := [
		[null, "malformed"], ["core.tend_garden", "malformed"], [{}, "malformed"],
		[{"goal": 7}, "malformed"], [{"goal": "core.invented"}, "unknown_goal"],
		[{"goal": "core.tend_garden", "step": "core.nope"}, "unknown_step"],
		[{"goal": "core.tend_garden", "step": "core.visit_stump"}, "step_not_in_goal"],
		[{"goal": "core.tend_garden", "step": "core.harvest_carrot"}, "step_out_of_order"],
		[{"goal": "core.tend_garden", "step": 4}, "malformed"]
	]
	for entry: Array in cases:
		var verdict: Dictionary = ledger.validate_proposal(ctx, entry[0])
		check(not verdict["ok"] and verdict["code"] == entry[1] and not str(verdict["reason"]).is_empty(),
			"rejected as %s: %s" % [entry[1], verdict["reason"]])
	var after_tend: Dictionary = ledger.validate_proposal(ctx,
		{"goal": "core.tend_garden", "step": "core.harvest_carrot", "done": ["core.tend_plot"]})
	check(after_tend["ok"], "an optional step is valid after the required step is done")
	var complete: Dictionary = ledger.validate_proposal(ctx,
		{"goal": "core.tend_garden", "done": ["core.tend_plot", "core.sort_seeds", "core.harvest_carrot"]})
	check(complete["ok"] == false and complete["code"] == "goal_complete", "a goal with every step done is complete")
	var no_ripe: Dictionary = ledger.validate_proposal(_context({"facts": {"garden.empty_bed": false, "garden.ready_count": 0}}),
		{"goal": "core.tend_garden", "step": "core.harvest_carrot", "done": ["core.tend_plot"]})
	check(not no_ripe["ok"] and no_ripe["code"] == "step_fact" or no_ripe["code"] == "step_out_of_order",
		"a step whose fact fails is rejected, not replaced")
	var hungry: Dictionary = ledger.validate_proposal(_context({"needs": {"hunger": 90.0}}), {"goal": "core.mine_stone"})
	check(not hungry["ok"] and hungry["code"] == "goal_need" and str(hungry["reason"]).contains("hunger"),
		"need failures name the need: " + str(hungry["reason"]))
	var night: Dictionary = ledger.validate_proposal(_context({"minute": 2 * 60}), {"goal": "core.tend_garden"})
	check(not night["ok"] and night["code"] == "goal_time", "time failures are coded")
	var wrong: Dictionary = ledger.validate_proposal(_context({"species": "frog"}), {"goal": "core.tend_garden"})
	check(not wrong["ok"] and wrong["code"] == "goal_who", "a goal closed to this species is rejected")
	var full: Dictionary = ledger.validate_proposal(_context({"inventory": {"ridge_stone": 2}}),
		{"goal": "core.mine_stone", "step": "core.quarry_stone"})
	check(not full["ok"] and full["code"] == "step_inventory_full", "a full inventory rejects the step: " + str(full["reason"]))
	var no_place: Dictionary = ledger.validate_proposal(_context({"places": ["home"]}),
		{"goal": "core.socialize", "step": "core.visit_stump"})
	check(not no_place["ok"] and no_place["code"] == "step_place_missing", "a missing place rejects the step")
	var cooled: Dictionary = ledger.validate_proposal(_context({"last_done": {"core.tend_garden": 590}}),
		{"goal": "core.tend_garden"})
	check(not cooled["ok"] and cooled["code"] == "goal_cooldown", "cooldown rejection is coded")
	check(ledger.explain(ctx, "core.socialize")["ok"], "explain reports an open goal")
	# Items: a synthetic action that requires a carried item.
	var synthetic: Object = LEDGER.new()
	synthetic.load_sources({"res://t/a.json": '{"actions":[{"id":"t.use","label":"Use","place":"stump","requires_items":{"ridge_stone":1}}],"goals":[{"id":"t.lay","label":"Lay","category":"x","steps":[{"action":"t.use"}]}]}'})
	check(not synthetic.validate_proposal(_context(), {"goal": "t.lay", "step": "t.use"})["ok"], "a required item must be carried")
	check(synthetic.validate_proposal(_context({"inventory": {"ridge_stone": 1}}), {"goal": "t.lay", "step": "t.use"})["ok"],
		"a carried required item passes")

func _check_saves() -> void:
	var ledger := _shipped()
	var empty: Dictionary = ledger.restore_progress(null)
	check(empty["residents"].is_empty() and empty["dormant"].is_empty(), "absent progress restores as empty")
	check(ledger.restore_progress("junk")["residents"].is_empty() and ledger.restore_progress({"schema": 99})["residents"].is_empty(),
		"malformed or newer progress restores as empty")
	var raw := {"schema": 1,
		"residents": {
			"himp": {"goal": "core.tend_garden", "done": ["core.tend_plot", "core.bogus", 5], "started": 600},
			"pip": {"goal": "modpack.juggle", "done": ["modpack.toss"], "started": 100},
			"bad": 12},
		"last_done": {"himp": {"core.socialize": 500, "modpack.juggle": 90}}}
	var state: Dictionary = ledger.restore_progress(raw)
	check(state["residents"]["himp"]["done"] == ["core.tend_plot"], "unknown steps are dropped from saved progress")
	check(not state["residents"].has("pip") and (state["dormant"] as Array).size() == 1,
		"an unknown goal id is parked as dormant, not loaded")
	check(state["last_done"]["himp"] == {"core.socialize": 500}, "unknown ids are dropped from cooldown history")
	var saved: Dictionary = ledger.progress_for_save(state)
	check(saved["residents"].has("pip") and saved["residents"]["pip"]["goal"] == "modpack.juggle",
		"dormant entries round-trip so re-enabling a mod restores them")
	check(saved["schema"] == 1, "saves carry a schema number")

func _check_scale() -> void:
	var actions: Array = []
	var goal_list: Array = []
	var places := PLACES.duplicate()
	var categories := ["garden", "mining", "foraging", "rest", "social", "mail", "craft", "travel", "play", "study"]
	for i in 500:
		actions.append({"id": "gen.act_%d" % i, "label": "Act %d" % i, "place": places[i % places.size()], "minutes": 10 + i % 30,
			"preconditions": [{"type": "fact", "key": "gen.flag_%d" % (i % 5), "equals": true}],
			"effects": [{"type": "need", "need": "hunger", "delta": -1}]})
		goal_list.append({"id": "gen.goal_%d" % i, "label": "Goal %d" % i, "category": categories[i % categories.size()],
			"tags": ["tag_%d" % (i % 25), "outdoors"],
			"who": {"species": ["gnome"]} if i % 3 != 0 else {},
			"preconditions": [{"type": "time", "from_hour": float(i % 12), "to_hour": float(12 + i % 12)}],
			"drives": [{"type": "need", "need": ["hunger", "thirst", "fatigue", "social", "wanderlust"][i % 5], "weight": 1.0 + (i % 7) * 0.1}],
			"trait_bias": {"Openness": 0.5},
			"steps": [{"action": "gen.act_%d" % i}], "cooldown_minutes": 30 + i % 90})
	var text := JSON.stringify({"schema_version": 1, "pack": "gen", "actions": actions, "goals": goal_list})
	var started := Time.get_ticks_usec()
	var ledger: Object = LEDGER.new()
	var ok: bool = ledger.load_sources({"res://gen/all.json": text}, {"known_places": PLACES})
	var load_ms := (Time.get_ticks_usec() - started) / 1000.0
	check(ok and ledger.goal_count() == 500, "a synthetic ledger of 500 goals loads and validates " + str(ledger.errors.slice(0, 2)))
	var ctx := _context({"facts": {"gen.flag_0": true, "gen.flag_1": true, "gen.flag_2": true, "gen.flag_3": true, "gen.flag_4": true}})
	started = Time.get_ticks_usec()
	var shown: Array[Dictionary] = []
	for round in 50:
		ctx["minute"] = (round * 29) % 1440
		shown = ledger.shortlist(ctx)
	var per_call_ms := (Time.get_ticks_usec() - started) / 1000.0 / 50.0
	print("Synthetic 500-goal ledger: load %.1f ms, shortlist %.2f ms per call" % [load_ms, per_call_ms])
	ctx["minute"] = 12 * 60
	shown = ledger.shortlist(ctx)
	check(load_ms < 2000.0, "500 goals load within two seconds")
	check(per_call_ms < 25.0, "a shortlist over 500 goals takes under 25 ms")
	check(shown.size() <= 8 and shown.size() > 0, "the shortlist stays small (%d entries)" % shown.size())
	var per_category := {}
	for entry in shown:
		per_category[entry["category"]] = int(per_category.get(entry["category"], 0)) + 1
	check(per_category.values().all(func(count: int) -> bool: return count <= 3), "no category floods the shortlist")
	check(ledger.goals_with_tag("tag_3").size() == 20, "the tag index scales: 20 goals carry tag_3")
	check(ledger.validate_proposal(ctx, {"goal": "gen.goal_999"})["code"] == "unknown_goal", "unknown ids reject quickly in a big ledger")

func _check_legacy_save() -> void:
	var directory := ProjectSettings.globalize_path("res://.development/goal-ledger-%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(directory)
	var world: GladeWorld = WORLD.new()
	root.add_child(world)
	world.open_world(directory, false)
	world.persist()
	var saved: Dictionary = world.journal.read("world")
	check(not saved.is_empty() and saved.has("goal_ledger") and saved.goal_ledger.get("schema", 0) == 1,
		"the world save carries the goal ledger progress key")
	world.free()
	var reopened: GladeWorld = WORLD.new()
	root.add_child(reopened)
	reopened.open_world(directory, false)
	check(reopened.cast.size() > 0, "a save without goal data still reopens")
	var ledger := _shipped()
	check(ledger.restore_progress(saved.get("goal_ledger"))["residents"].is_empty(), "missing ledger progress in a legacy save restores cleanly")
	reopened.free()

func check(condition: bool, label: String) -> void:
	checks += 1
	if condition:
		print("PASS ", label)
	else:
		failed += 1
		push_error("FAIL " + label)
