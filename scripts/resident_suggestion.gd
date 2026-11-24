extends RefCounted

## Resolves untrusted model output to an action that the simulation offered.
## The simulation still rechecks current eligibility before applying the action.
static func action_for(entry: Dictionary, offered_actions: Array, actions: Dictionary,
		target_overrides: Dictionary = {}) -> String:
	var action_value: Variant = entry.get("action", "")
	if action_value is String and offered_actions.has(action_value):
		return action_value
	var goal_value: Variant = entry.get("goal")
	if not goal_value is Dictionary:
		return ""
	var activity_value: Variant = goal_value.get("activity")
	var target_value: Variant = goal_value.get("target")
	if not activity_value is String or not target_value is String:
		return ""
	for action: String in offered_actions:
		if not actions.has(action):
			continue
		var expected := goal_for(action, actions, target_overrides)
		if activity_value == expected.activity and target_value == expected.target:
			return action
	return ""

static func goal_for(action: String, actions: Dictionary, target_overrides: Dictionary) -> Dictionary:
	var activity := "play" if action == "pond_play" else "push" if action.begins_with("push_") else action
	return {"activity": activity,
		"target": str(target_overrides.get(action, actions[action][0]))}
