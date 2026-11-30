class_name ContextNarrator
extends RefCounted

# Turns one resident's structured character and world context into short English prose, so a small
# model reads a situation instead of nested JSON. Offered actions, goals and goal ids stay structured
# beside it (see GladeBrain._prompt_context). Prototyped in tools/decision_bench/narrator.py.

const PRESSING_NEEDS := ["hunger", "thirst", "fatigue", "social", "boredom", "damp", "warmth", "unease", "homesickness"]
const PRESSING_AT := 60

static func situation(character: Dictionary, world_context: Dictionary) -> String:
	var lines: Array[String] = []
	var name := str(character.get("name", "This resident"))
	var who := "%s is a %s" % [name, str(character.get("species", "resident"))]
	var usual := str(character.get("usual_activities", "")).rstrip(".")
	if not usual.is_empty():
		who += " (%s)" % usual
	lines.append(who + ".")
	var voice := str(character.get("voice", "")).rstrip(".")
	if not voice.is_empty():
		lines.append("Voice: %s." % voice)
	var personality: Dictionary = character.get("personality", {})
	if not personality.is_empty():
		var traits: Array[String] = []
		for trait_name: String in personality:
			traits.append("%s %s/5" % [trait_name.to_lower(), str(personality[trait_name])])
		lines.append("Temperament: %s." % ", ".join(traits))
	var quirks: Array = character.get("quirks", [])
	if not quirks.is_empty():
		var habits: Array[String] = []
		for quirk: Variant in quirks:
			habits.append(str(quirk).rstrip(".").to_lower())
		lines.append("Quirks: %s." % "; ".join(habits))
	if character.has("home"):
		lines.append("Home: %s." % str(character.home))
	if character.has("wolfy"):
		lines.append(str(character.wolfy))
	var needs: Dictionary = world_context.get("needs", {})
	var location: Dictionary = world_context.get("location", {})
	var place := str(location.get("place", location.get("region", "")))
	var scene := "It is day %s, %s (%s), %s." % [str(world_context.get("day", 1)), str(world_context.get("time", "")),
		str(world_context.get("time_period", "")), str(world_context.get("weather", "calm"))]
	scene += " %s is at %s" % [name, place if not place.is_empty() else "an unnamed spot"]
	var feeling := str(needs.get("feeling", world_context.get("mood", "")))
	scene += " and is feeling %s." % feeling if not feeling.is_empty() else "."
	lines.append(scene)
	var activity := str(world_context.get("current_activity", ""))
	if not activity.is_empty() and activity != "Waiting for the next decision":
		lines.append("Currently: %s." % activity.rstrip("."))
	var pressing: Array[String] = []
	var summary := str(needs.get("summary", ""))
	if not summary.is_empty() and summary != "comfortable":
		pressing.append(summary)
	for need_name: String in PRESSING_NEEDS:
		var value: Variant = needs.get(need_name)
		if (value is int or value is float) and float(value) >= PRESSING_AT:
			pressing.append("%s is high" % need_name)
	if not pressing.is_empty():
		lines.append("Needs: %s." % ", ".join(pressing))
	var open_goal: Dictionary = world_context.get("open_goal", {})
	if not open_goal.is_empty():
		if open_goal.has("step"):
			var doing := str(open_goal.get("doing", ""))
			lines.append("Open goal: %s, step %s of %s%s." % [str(open_goal.get("label", "")).to_lower(),
				str(open_goal.step), str(open_goal.get("of", "?")), " (" + doing.to_lower() + ")" if not doing.is_empty() else ""])
		else:
			lines.append("No open goal.")
	var current_action := str(world_context.get("current_action", ""))
	if not current_action.is_empty() and current_action != "none":
		lines.append("Current action: %s." % current_action.to_lower().rstrip("."))
	var nearby: Dictionary = world_context.get("nearby", {})
	var places: Array = nearby.get("places", [])
	if not places.is_empty():
		lines.append("Close by: %s." % _join(places))
	var surroundings: Dictionary = world_context.get("surroundings", {})
	if not SituationalAwareness.is_blank(surroundings):
		var facts: Array = SituationalAwareness.facts(surroundings)
		if not facts.is_empty():
			lines.append("Around: %s." % "; ".join(facts))
	var neighbours: Array = nearby.get("residents", [])
	if not neighbours.is_empty() and surroundings.get("neighbours", []).is_empty():
		lines.append("Nearby residents: %s." % _join(neighbours))
	for relation: Variant in world_context.get("relationships", []):
		if relation is Dictionary:
			lines.append("Knows %s (familiarity %s)." % [str(relation.get("resident", relation.get("id", "someone"))),
				str(relation.get("familiarity", relation.get("score", "?")))])
	var carried: Array[String] = []
	for item: Variant in world_context.get("inventory", {}).get("items", []):
		carried.append(str(item.get("name", "")) if item is Dictionary else str(item))
	if not carried.is_empty():
		lines.append("Carrying: %s." % _join(carried))
	var last_result := str(world_context.get("last_action_result", ""))
	if not last_result.is_empty():
		lines.append("Last: %s" % last_result)
	for event: Variant in world_context.get("recent_events", []):
		lines.append("Remembers: %s" % str(event))
	for clue: Variant in world_context.get("ground_clues", []):
		lines.append("Notices: %s" % str(clue))
	var thoughts: Array = world_context.get("recent_thoughts", {}).get("items", [])
	if not thoughts.is_empty():
		var recent: Array[String] = []
		for thought: Variant in thoughts:
			recent.append(str(thought))
		lines.append("Recent thoughts, oldest to newest (do not repeat them): %s" % " | ".join(recent))
	return " ".join(lines)

static func _join(items: Array) -> String:
	var texts: Array[String] = []
	for item: Variant in items:
		if not str(item).is_empty():
			texts.append(str(item))
	if texts.size() <= 1:
		return "".join(texts)
	return ", ".join(texts.slice(0, texts.size() - 1)) + " and " + texts.back()
