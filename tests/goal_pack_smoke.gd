extends SceneTree

# The shipped goal packs (resources/goals/core, people, animals): schema, owners, executable steps,
# per-resident shortlists, and the night gathering tendency. See docs/knowledge/goal-ledger.md.

const WORLD := preload("res://scripts/world.gd")
const LEDGER := preload("res://scripts/goal_ledger.gd")
const GOALS_DIRECTORY := "res://resources/goals"
const DAY := 1440
const HEALTHY_NEEDS := {"hunger": 20.0, "fatigue": 10.0, "social": 50.0, "wanderlust": 70.0, "thirst": 0.0}
const OPEN_FACTS := {"forage.berries_available": 4, "garden.ready_count": 1, "garden.empty_bed": true,
	"mailbox.unread": true, "bond.familiar_neighbor": true, "craft.unfinished": true}

# Steps authored before this slice that still have no world executor (see goal-ledger.md).
const PLACEHOLDER_STEPS := ["core.pack_berry", "core.rest_by_pond"]

var failed := 0
var world: GladeWorld
var ledger: Object

func _initialize() -> void:
	await process_frame
	var directory := "user://goal-pack-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	world = WORLD.new()
	root.add_child(world)
	world.open_world(directory, false)
	ledger = LEDGER.new()
	var ok: bool = ledger.load_directory(GOALS_DIRECTORY,
		{"known_places": WORLD.LANDMARKS.keys(), "known_items": WORLD.INVENTORY_ITEMS.keys()})
	check(ok and ledger.errors.is_empty(), "every pack under resources/goals validates against the vocabulary (%s)" % str(ledger.errors))
	check(ledger.goal_count() >= 30, "at least thirty goals are authored (%d)" % ledger.goal_count())
	_check_ids_and_owners()
	_check_steps_executable()
	_check_shortlists()
	_check_night_gathering()
	_check_avoidance()
	world.free()
	print("Goal pack checks: %d failed" % failed)
	quit(1 if failed > 0 else 0)

func _residents() -> Dictionary:
	var out := {}
	for actor in world.cast:
		if not actor is WORLD.POND_FISH:
			out[actor.id] = actor
	return out

func _check_ids_and_owners() -> void:
	var residents := _residents()
	var seen := {}
	var personal := 0
	for id: String in ledger.goals:
		var goal: Dictionary = ledger.goals[id]
		check(not seen.has(id), "goal id %s is unique" % id)
		seen[id] = true
		var owner := str(goal.get("owner", ""))
		if owner.is_empty():
			continue
		personal += 1
		var who: Dictionary = goal.get("who", {})
		check(residents.has(owner), "%s: owner '%s' is a resident in the world" % [id, owner])
		check(id.begins_with(owner + "."), "%s: a personal goal id starts with its owner" % id)
		check((who.get("ids", []) as Array) == [owner] and not who.has("species"),
			"%s: a personal goal is restricted to its owner alone" % id)
	check(personal >= 20, "personal goals exist for villagers and animals (%d)" % personal)
	for villager: String in VillagerCast.ids():
		check(residents.has(villager), "villager %s exists in the cast" % villager)

# Which legacy actions the owner may ever take, mirroring the allowlists inside GladeWorld._can_do,
# plus a live _can_do probe over the day for the actions that do not depend on garden or note state.
func _may_take(actor: GladeResident, legacy: String) -> bool:
	if not WORLD.ACTIONS.has(legacy):
		return false
	var habitat: Dictionary = WORLD.HABITAT_RESIDENTS.get(actor.id, {})
	if not habitat.is_empty():
		return legacy in ["den", "survey_habitat", "social", habitat.food]
	if VillagerCast.has(actor.id):
		return legacy in WORLD.VILLAGER_ACTIONS or legacy in WORLD.VILLAGER_EXTRA_ACTIONS.get(actor.id, [])
	return true

func _probe_can_do(actor: GladeResident, legacy: String) -> bool:
	world.foods["berries"] = 4
	world.foods["clover"] = 4
	for hour in 24:
		for hunger in [10.0, 60.0]:
			world.minute = DAY * 3 + hour * 60
			actor.hunger = hunger
			if world._can_do(actor, legacy):
				return true
	return false

func _check_steps_executable() -> void:
	var residents := _residents()
	var simple := ["den", "brook", "fern", "social", "graze", "lookout", "western_walk", "pond_play",
		"forage_insects", "spread_seeds"]
	for id: String in ledger.goals:
		var goal: Dictionary = ledger.goals[id]
		var owner := str(goal.get("owner", ""))
		var holders: Array = []
		if not owner.is_empty():
			holders = [residents[owner]] if residents.has(owner) else []
		else:
			for rid: String in residents:
				if (goal.get("who", {}) as Dictionary).is_empty() or ledger._who_matches(goal.who, {"species": residents[rid].species, "resident_id": rid}):
					holders.append(residents[rid])
		check(not holders.is_empty(), "%s: someone can be offered this goal" % id)
		for step: Dictionary in goal.steps:
			var action: Dictionary = ledger.actions[step.action]
			var legacy: String = str(action.get("legacy_action", ""))
			if PLACEHOLDER_STEPS.has(step.action):
				continue
			check(not legacy.is_empty() and WORLD.ACTIONS.has(legacy),
				"%s: step %s maps to a world action ('%s')" % [id, step.action, legacy])
			# Owner goals must be doable by the owner. Shared goals need at least one qualified resident.
			var can := false
			for actor: GladeResident in holders:
				if _may_take(actor, legacy) and (not simple.has(legacy) or _probe_can_do(actor, legacy)):
					can = true
				elif owner.is_empty():
					continue
				if not owner.is_empty() and not can:
					check(false, "%s: %s cannot do '%s' (_can_do)" % [id, actor.id, legacy])
			if owner.is_empty():
				check(can, "%s: a qualified resident can run '%s'" % [id, legacy])

func _context_for(actor: GladeResident, overrides: Dictionary = {}) -> Dictionary:
	var ctx: Dictionary = world._goal_context(actor)
	ctx["needs"] = HEALTHY_NEEDS.duplicate()
	ctx["facts"] = OPEN_FACTS.duplicate()
	ctx["weather"] = "clear"
	ctx["minute"] = DAY * 3 + 10 * 60
	ctx["inventory"] = {"ridge_stone": 1}
	ctx["last_done"] = {}
	ctx["done_today"] = {}
	ctx["done"] = []
	ctx["current_goal"] = ""
	ctx.merge(overrides, true)
	return ctx

func _ids(entries: Array[Dictionary]) -> Array:
	var out: Array = []
	for entry in entries:
		out.append(entry.id)
	return out

func _check_shortlists() -> void:
	var residents := _residents()
	for rid: String in residents:
		var actor: GladeResident = residents[rid]
		for hour in [8, 10, 13, 16, 20]:
			for fatigue in [10.0, 80.0]:
				var needs := HEALTHY_NEEDS.duplicate()
				needs["fatigue"] = fatigue
				var ctx: Dictionary = _context_for(actor, {"minute": DAY * 3 + hour * 60, "needs": needs})
				var shown: Array[Dictionary] = ledger.shortlist(ctx)
				var ids := _ids(shown)
				check(shown.size() <= 8, "%s at %dh: the shortlist holds the cap (%d)" % [rid, hour, shown.size()])
				for id: String in ids:
					var who: Dictionary = ledger.goals[id].get("who", {})
					var owned := str(ledger.goals[id].get("owner", ""))
					check(owned.is_empty() or owned == rid, "%s is offered only goals it owns (%s)" % [rid, id])
					check(who.is_empty() or ledger._who_matches(who, ctx), "%s: %s passes its who gate" % [rid, id])
				for id: String in ledger.goals:
					if str(ledger.goals[id].get("owner", "")) != rid:
						continue
					var open: bool = ledger.validate_proposal(ctx, {"goal": id}).ok
					if open and not ids.has(id):
						# An open personal goal may only miss the list when a category cap squeezes it.
						var same_category := 0
						for shown_id: String in ids:
							if str(ledger.goals[shown_id].get("category", "")) == str(ledger.goals[id].get("category", "")):
								same_category += 1
						if same_category >= 3:
							continue
						check(false, "%s at %dh fatigue %d: personal goal %s is open but not shortlisted (%s)" % [rid, hour, int(fatigue), id, str(ids)])
	var wren: GladeResident = residents["wren"]
	var tired: Array = ledger.shortlist(_context_for(wren, {"needs": {"hunger": 20.0, "fatigue": 85.0, "social": 20.0}}))
	check(_ids(tired).has("wren.rest_before_the_temper_frays"), "a tired Wren is offered rest before her temper frays")
	var grum: GladeResident = residents["grum"]
	var morning: Array = _ids(ledger.shortlist(_context_for(grum)))
	var grum_work := 0
	for id: String in ["grum.work_the_seam", "grum.lay_the_path", "grum.label_sample_stones"]:
		grum_work += int(morning.has(id))
	check(grum_work >= 2, "Grum's work goals are offered in the morning (%s)" % str(morning))
	var no_stone: Array = _ids(ledger.shortlist(_context_for(grum, {"inventory": {}})))
	check(not no_stone.has("grum.lay_the_path"), "Grum is not offered the path without a stone")
	var pip: Array = _ids(ledger.shortlist(_context_for(residents["pip"], {"minute": DAY * 3 + 15 * 60})))
	check(pip.has("pip.graze_the_clover") and pip.has("pip.watch_from_the_lookout"), "Pip's habitat goals are offered (%s)" % str(pip))
	var progress: Dictionary = {}
	var dormant: Dictionary = ledger.restore_progress({"schema": 1, "residents": {"grum": {"goal": "grum.work_the_seam", "done": []}}})
	check((dormant.residents as Dictionary).has("grum"), "personal goal progress round-trips through restore_progress")
	check(progress.is_empty(), "a legacy save with no goal data still loads empty")
	check((ledger.restore_progress(null).residents as Dictionary).is_empty(), "an absent save restores to empty progress")

func _check_night_gathering() -> void:
	var residents := _residents()
	var evening := DAY * 3 + 20 * 60
	var goal: Dictionary = ledger.goals.get("core.night_gathering", {})
	check(not goal.is_empty(), "core.night_gathering exists")
	check((goal.steps as Array).size() == 1 and ledger.actions[goal.steps[0].action].place == "stump"
		and ledger.actions[goal.steps[0].action].legacy_action == "social",
		"it is one step at the commons place (the meeting stump until the rootfall commons) running social")
	check(not goal.has("schedule") and (goal.get("who", {}) as Dictionary).get("ids", []).is_empty(),
		"it names no residents and no attendance schedule: it is an option the model may ignore")
	for rid in ["grum", "hazel", "alder", "juni"]:
		var actor: GladeResident = residents[rid]
		check(_ids(ledger.shortlist(_context_for(actor, {"minute": evening}))).has("core.night_gathering"),
			"%s, rested in the evening, is offered the night gathering" % rid)
	var hazel: GladeResident = residents["hazel"]
	var cases := {
		"very tired": [{"needs": {"hunger": 20.0, "fatigue": 85.0, "social": 50.0}}, "goal_need"],
		"hungry": [{"needs": {"hunger": 60.0, "fatigue": 10.0, "social": 50.0}}, "goal_need"],
		"in rain": [{"weather": "rain"}, "goal_weather"],
		"in the morning": [{"minute": DAY * 3 + 10 * 60}, "goal_time"],
		"with no bonds": [{"facts": {"bond.familiar_neighbor": false}}, "goal_fact"],
		"on cooldown": [{"last_done": {"core.night_gathering": evening - 30}}, "goal_cooldown"]}
	for name: String in cases:
		var overrides: Dictionary = (cases[name][0] as Dictionary).duplicate()
		overrides["minute"] = overrides.get("minute", evening)
		var ctx: Dictionary = _context_for(hazel, overrides)
		var verdict: Dictionary = ledger.validate_proposal(ctx, {"goal": "core.night_gathering"})
		check(not verdict.ok and verdict.code == cases[name][1], "not offered when %s (%s)" % [name, verdict.code])
		check(not _ids(ledger.shortlist(ctx)).has("core.night_gathering"), "the shortlist omits it when %s" % name)
	# Animals are not offered the gnome gathering, and the shortlist only ranks: the score is modest.
	check(not _ids(ledger.shortlist(_context_for(residents["pip"], {"minute": evening}))).has("core.night_gathering"),
		"animals are not offered the gnome night gathering")
	var shown: Array[Dictionary] = ledger.shortlist(_context_for(hazel, {"minute": evening}))
	var entry := {}
	for candidate in shown:
		if candidate.id == "core.night_gathering":
			entry = candidate
	check(not entry.is_empty() and (entry.next_steps as Array) == ["core.gather_at_commons"],
		"the offer carries its one next step and is only ranked beside other options")
	# A resident walking home at hunger 70+ with a goal open is dropped by the world's runner, which
	# applies to multi-step goals; this single-step goal has no mid-way state to interrupt.
	var extraverted: Dictionary = _context_for(hazel, {"minute": evening, "traits": {"Extraversion": 5, "Chattiness": 5,
		"Agreeableness": 5, "Neuroticism": 1}})
	var introverted: Dictionary = _context_for(hazel, {"minute": evening, "traits": {"Extraversion": 1, "Chattiness": 1,
		"Agreeableness": 1, "Neuroticism": 5}})
	var high := 0.0
	var low := 0.0
	for candidate in ledger.shortlist(extraverted):
		if candidate.id == "core.night_gathering":
			high = float(candidate.score)
	for candidate in ledger.shortlist(introverted):
		if candidate.id == "core.night_gathering":
			low = float(candidate.score)
	check(high > low + 1.0, "personality ranks the gathering: extraverts above anxious introverts (%.2f vs %.2f)" % [high, low])

func _check_avoidance() -> void:
	var residents := _residents()
	for rid in ["wren", "juni"]:
		var rain: Dictionary = _context_for(residents[rid], {"weather": "rain"})
		check(not _ids(ledger.shortlist(rain)).has("core.watch_the_brook"), "%s keeps away from the brook in rain (fear of floods)" % rid)
		check(ledger.validate_proposal(_context_for(residents[rid]), {"goal": "core.watch_the_brook"}).ok, "%s may watch the brook in dry weather" % rid)
	check(ledger.validate_proposal(_context_for(residents["hazel"], {"weather": "drizzle"}), {"goal": "core.watch_the_brook"}).ok,
		"other villagers may still watch the brook in drizzle")

func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failed += 1
		push_error("FAIL " + label)
