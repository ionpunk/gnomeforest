extends SceneTree

const WORLD := preload("res://scripts/world.gd")

var failed := 0

func _initialize() -> void:
	await process_frame
	var directory := "user://villager-residents-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var world: GladeWorld = WORLD.new()
	root.add_child(world)
	world.open_world(directory, false)
	var ids := VillagerCast.ids()
	check(ids.size() == 10, "the villager data lists ten villagers")
	var seen := {}
	var contexts := {}
	for context: Dictionary in world.perception(false):
		contexts[str(context.get("id"))] = context
	for villager_id: String in ids:
		var resident: GladeResident = world._conversation_resident(villager_id)
		check(resident != null and resident.species == "gnome", "%s is a gnome resident" % villager_id)
		if resident == null:
			continue
		seen[resident.spot] = true
		check(resident.profile_rating("Extraversion") == int(NeedsTraits.VILLAGER_TRAITS[villager_id].Extraversion),
			"%s carries the proposed Big Five traits" % villager_id)
		check(not resident.thought_voice().is_empty() and resident.profile_abilities().contains("wants"),
			"%s has a voice and abilities from the bio" % villager_id)
		check(not world._route_for_action(resident, "den").is_empty(), "%s can reach home" % villager_id)
		var context: Dictionary = contexts.get(villager_id, {})
		var offered: Array = context.get("offered_actions", [])
		var allowed := true
		for action: String in offered:
			if not action in GladeWorld.VILLAGER_ACTIONS and not action.begins_with(GladeWorld.TALK_PREFIX) 					and not action in GladeWorld.VILLAGER_EXTRA_ACTIONS.get(villager_id, []):
				allowed = false
		check(context.has("character") and context.character.has("home") and allowed
			and not offered.has("rest") and not offered.has("read"),
			"%s is offered only villager actions (plus their own) and a named home" % villager_id)
	check(seen.size() >= 6, "villagers start at their own homesteads, not in one spot")
	_extra_checks(world)
	# Saves keep them, and a legacy save without them spawns them fresh.
	var grum: GladeResident = world._conversation_resident("grum")
	grum.hunger = 61.0
	check(world.persist(), "the world saves with villagers")
	world.free()
	await process_frame
	var reopened: GladeWorld = WORLD.new()
	root.add_child(reopened)
	reopened.open_world(directory, false)
	check(reopened._conversation_resident("grum").hunger >= 61.0, "a villager's state survives reopening")
	var journal: GladeJournal = reopened.journal
	var data: Dictionary = journal.read("world")
	for villager_id: String in ids:
		(data.actors as Dictionary).erase(villager_id)
	data["saved_at"] = Time.get_unix_time_from_system() + 1.0
	check(journal.write("world", data), "prepare a legacy save without villagers")
	reopened.free()
	await process_frame
	var legacy: GladeWorld = WORLD.new()
	root.add_child(legacy)
	legacy.open_world(directory, false)
	check(legacy._conversation_resident("juni") != null and legacy.cast.size() == 10 + ids.size(),
		"a legacy save loads and the villagers spawn fresh")
	legacy.free()
	await process_frame
	for path: String in DirAccess.get_files_at(directory):
		DirAccess.remove_absolute(directory.path_join(path))
	DirAccess.remove_absolute(directory)
	print("Villager resident checks: %d failed" % failed)
	quit(1 if failed > 0 else 0)

func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failed += 1
		push_error("FAIL " + label)

# Appended checks, run from _initialize through _extra_checks().
func _extra_checks(world: GladeWorld) -> void:
	var grum: GladeResident = world._conversation_resident("grum")
	var pebble: GladeResident = world._conversation_resident("pebble")
	var juni: GladeResident = world._conversation_resident("juni")
	check(world._bond_score(grum, pebble) > 0 and world._bond_score(pebble, grum) > 0,
		"a parent and child start out bonded")
	check(world._bond_score(grum, juni) == 0, "villagers from unrelated households start without a bond")
	# One inference request covers at most MAX_INFERENCE_BATCH waiting residents, taking turns.
	for actor in world.cast:
		actor.trail.clear()
		actor.until = -1
	var first := world.perception(false, true)
	var second := world.perception(false, true)
	var first_ids := first.map(func(entry: Dictionary) -> String: return entry.id)
	var second_ids := second.map(func(entry: Dictionary) -> String: return entry.id)
	check(first.size() == GladeWorld.MAX_INFERENCE_BATCH and second.size() == GladeWorld.MAX_INFERENCE_BATCH,
		"a request is capped at the batch limit even with every resident waiting")
	var overlap := 0
	for resident_id: String in second_ids:
		if first_ids.has(resident_id):
			overlap += 1
	check(overlap <= maxi(0, 2 * GladeWorld.MAX_INFERENCE_BATCH - world.cast.size()) and second_ids.size() > 0, "the next request starts with the residents not yet asked")
	var covered := {}
	for resident_id: String in first_ids + second_ids:
		covered[resident_id] = true
	var third := world.perception(false, true)
	for entry: Dictionary in third:
		covered[entry.id] = true
	check(covered.size() == world.cast.size(), "every resident gets a turn within a few requests")
