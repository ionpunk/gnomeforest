extends RefCounted

# Per-resident goal and action history for the Goals tab (docs/knowledge/goal-ledger.md, "Goal history").
# It only records what the world already decided: a goal started, its steps done, how it ended (completed,
# abandoned with the interrupt's reason, or replaced by another pick) and plain actions the model or the
# chooser picked. It never starts, advances or ends anything itself and holds no behaviour.

const MAX_ENTRIES := 20  # Per resident; the oldest finished entry goes first and an open goal is never trimmed.
const SCHEMA_VERSION := 1
const STATUSES := ["open", "completed", "abandoned", "replaced"]

var entries := {}  # resident id -> Array[Dictionary], oldest first

# Entry fields. Goal: {kind: "goal", goal, label, done: [step ids], started, ended (-1 while open), status, reason}.
# Action: {kind: "action", action, label, started}.

func _list(resident_id: String) -> Array:
	if not entries.has(resident_id):
		entries[resident_id] = []
	return entries[resident_id]

# The resident's open goal entry (a live reference), or {}.
func open_entry(resident_id: String) -> Dictionary:
	var list: Array = entries.get(resident_id, [])
	for index in range(list.size() - 1, -1, -1):
		if str(list[index].get("status", "")) == "open":
			return list[index]
	return {}

# A goal starts. Any goal still open for this resident is closed as replaced first.
func begin(resident_id: String, goal_id: String, label: String, minute: int, done: Array = []) -> void:
	finish(resident_id, "replaced", "another choice took over", minute)
	_list(resident_id).append({"kind": "goal", "goal": goal_id, "label": label, "done": done.duplicate(),
		"started": minute, "ended": -1, "status": "open", "reason": ""})
	_trim(resident_id)

# The open goal's finished steps, copied from the world's progress state.
func sync_steps(resident_id: String, goal_id: String, done: Array) -> void:
	var entry := open_entry(resident_id)
	if not entry.is_empty() and str(entry.goal) == goal_id:
		entry["done"] = done.duplicate()

# Closes the open goal. status: completed, abandoned or replaced. No-op when no goal is open.
func finish(resident_id: String, status: String, reason: String, minute: int) -> void:
	var entry := open_entry(resident_id)
	if entry.is_empty():
		return
	entry["status"] = status
	entry["reason"] = reason
	entry["ended"] = minute

# A plain action pick that is not a goal.
func action(resident_id: String, action_id: String, label: String, minute: int) -> void:
	_list(resident_id).append({"kind": "action", "action": action_id, "label": label, "started": minute})
	_trim(resident_id)

func _trim(resident_id: String) -> void:
	var list := _list(resident_id)
	while list.size() > MAX_ENTRIES:
		var removed := false
		for index in list.size():
			if str(list[index].get("status", "")) != "open":
				list.remove_at(index)
				removed = true
				break
		if not removed:
			return

func capture() -> Dictionary:
	return {"schema": SCHEMA_VERSION, "residents": entries.duplicate(true)}

# Absent, newer or malformed data loads as empty (older saves have no history); bad entries are dropped.
func restore(raw: Variant) -> void:
	entries = {}
	if not raw is Dictionary or typeof((raw as Dictionary).get("schema")) not in [TYPE_INT, TYPE_FLOAT] \
			or int((raw as Dictionary).get("schema")) > SCHEMA_VERSION:
		return
	var residents: Variant = (raw as Dictionary).get("residents")
	if not residents is Dictionary:
		return
	for resident_id: Variant in residents:
		if not resident_id is String or not residents[resident_id] is Array:
			continue
		var kept: Array = []
		for item: Variant in residents[resident_id]:
			var entry := _clean(item)
			if not entry.is_empty():
				kept.append(entry)
		if kept.size() > MAX_ENTRIES:
			kept = kept.slice(kept.size() - MAX_ENTRIES)
		if not kept.is_empty():
			entries[resident_id] = kept

func _clean(item: Variant) -> Dictionary:
	if not item is Dictionary:
		return {}
	var source: Dictionary = item
	var kind := str(source.get("kind", ""))
	if not _is_number(source.get("started")):
		return {}
	if kind == "action":
		if not source.get("action") is String or not source.get("label") is String:
			return {}
		return {"kind": "action", "action": source.action, "label": source.label, "started": int(source.started)}
	if kind != "goal" or not source.get("goal") is String or not source.get("label") is String \
			or not str(source.get("status", "")) in STATUSES:
		return {}
	var done: Array = []
	if source.get("done") is Array:
		for step: Variant in source.done:
			if step is String:
				done.append(step)
	return {"kind": "goal", "goal": source.goal, "label": source.label, "done": done,
		"started": int(source.started), "ended": int(source.get("ended", -1)) if _is_number(source.get("ended")) else -1,
		"status": source.status, "reason": str(source.get("reason", ""))}

func _is_number(value: Variant) -> bool:
	return typeof(value) in [TYPE_INT, TYPE_FLOAT]

# Makes the history agree with the live progress after a load: an open entry whose goal is no longer
# open is closed as abandoned, and an open goal with no entry (a save from before the history) gets one.
func reconcile(progress_residents: Dictionary, ledger: Object, minute: int) -> void:
	for resident_id: Variant in entries.keys():
		var entry := open_entry(str(resident_id))
		if entry.is_empty():
			continue
		var state: Dictionary = progress_residents.get(resident_id, {})
		if str(state.get("goal", "")) != str(entry.goal):
			finish(str(resident_id), "abandoned", "it was set aside", minute)
	for resident_id: Variant in progress_residents:
		var state: Dictionary = progress_residents[resident_id]
		var goal_id := str(state.get("goal", ""))
		if goal_id.is_empty() or not open_entry(str(resident_id)).is_empty():
			continue
		var goal: Dictionary = ledger.goals.get(goal_id, {})
		begin(str(resident_id), goal_id, str(goal.get("label", goal_id)), int(state.get("started", minute)),
			state.get("done", []))

# --- View model for the Goals tab -----------------------------------------------------------------

# {current: {} or a goal view, past: [views, newest first]}. A goal view is the entry plus
# steps: [{action, label, optional, repeat, count, state: done|current|open}], reached and total
# (required steps finished and required steps overall). Actions are views with no steps.
func view(resident_id: String, ledger: Object, running := false) -> Dictionary:
	var result := {"current": {}, "past": []}
	var list: Array = entries.get(resident_id, [])
	for index in range(list.size() - 1, -1, -1):
		var entry: Dictionary = list[index]
		var shown := entry.duplicate(true)
		if str(entry.kind) == "goal":
			var steps := _steps(ledger, entry, running)
			shown["steps"] = steps.rows
			shown["reached"] = steps.reached
			shown["total"] = steps.total
			if str(entry.status) == "open":
				if (result.current as Dictionary).is_empty():
					result["current"] = shown
				continue
		(result.past as Array).append(shown)
	return result

func _steps(ledger: Object, entry: Dictionary, running := false) -> Dictionary:
	var done: Array = entry.get("done", [])
	var goal: Dictionary = ledger.goals.get(str(entry.goal), {})
	var rows: Array = []
	var reached := 0
	var total := 0
	var marked_current := false
	var live := str(entry.status) == "open"
	for step: Dictionary in goal.get("steps", []):
		var action_id := str(step.action)
		var repeat := int(step.get("repeat", 1))
		var optional := bool(step.get("optional", false))
		var count := done.count(action_id)
		var state := "open"
		if count >= repeat:
			state = "done"
			# The step the resident is carrying out right now is the current one, not yet done.
			if live and running and not done.is_empty() and str(done.back()) == action_id and not optional and count == done.count(action_id):
				state = "current"
				marked_current = true
		elif not optional and live and not marked_current:
			state = "current"
			marked_current = true
		if not optional:
			total += repeat
			reached += mini(count, repeat)
		rows.append({"action": action_id, "label": str(ledger.actions.get(action_id, {}).get("label", action_id)),
			"optional": optional, "repeat": repeat, "count": mini(count, repeat), "state": state})
	if goal.is_empty():
		# The goal left the ledger (a removed mod): show what was done.
		for step_id: Variant in done:
			rows.append({"action": str(step_id), "label": str(ledger.actions.get(str(step_id), {}).get("label", step_id)),
				"optional": false, "repeat": 1, "count": 1, "state": "done"})
		reached = done.size()
		total = done.size()
	return {"rows": rows, "reached": reached, "total": total}
