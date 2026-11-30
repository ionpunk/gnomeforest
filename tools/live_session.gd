extends SceneTree

# A live play session without a window (System 1 item): the real game scene (glade.tscn) with the
# Qwen3 thought writer on Ollama and the Decider chooser on llama-server, both live, for a number of
# real minutes. Writes a report of every chooser decision, the thoughts written, goals and events to
# .development/live-session/. Nothing is scripted: the residents act only on the models' picks.
#
# Needs: Ollama with the Qwen3 model, and tools/start_chooser.ps1 running.
# Run (with APPDATA pointed at a scratch folder so the real save is untouched):
#   godot --headless --path . -s tools/live_session.gd -- --minutes=15

const OUT_DIR := "res://.development/live-session"
const MODEL := "qwen3:4b-instruct-2507-q4_K_M"

var glade: Node
var decisions: Array[Dictionary] = []
var thoughts := {}  # resident -> Array of thoughts seen
var started_ms := 0
var started_minute := 0

func _initialize() -> void:
	var minutes := 15.0
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--minutes="):
			minutes = float(argument.get_slice("=", 1))
	glade = (load("res://glade.tscn") as PackedScene).instantiate()
	root.add_child(glade)
	await process_frame
	await process_frame
	var config: Dictionary = GladeBrain.DEFAULTS.duplicate(true)
	config.mode = 1  # local (Ollama)
	config.model = MODEL
	config.chooser_enabled = true
	glade.brain.configure(config, "")
	glade._on_settings_applied({"brook_ambience": false, "ambience_volume": 0.0, "sfx_volume": 0.0}, false, "")
	glade.chooser.decided.connect(_on_decided)
	started_ms = Time.get_ticks_msec()
	started_minute = glade.world.minute
	print("Live session: %.1f real minutes, chooser %s, thought model %s" % [minutes, config.chooser_url, MODEL])
	var next_report := 60.0
	while (Time.get_ticks_msec() - started_ms) / 1000.0 < minutes * 60.0:
		await process_frame
		_collect_thoughts()
		var elapsed := (Time.get_ticks_msec() - started_ms) / 1000.0
		if elapsed >= next_report:
			next_report += 60.0
			print("%3d s: game minute %d, %d decisions, status: %s | %s" % [int(elapsed),
				glade.world.minute - started_minute, decisions.size(), glade.brain_status, glade.chooser_status])
	_write_report()
	glade.queue_free()
	await process_frame
	quit(0)

func _on_decided(_resident_id: String, _result: Dictionary) -> void:
	# The game's own handler ran first and appended its outcome.
	if glade.chooser_outcomes.is_empty():
		return
	var outcome: Dictionary = glade.chooser_outcomes.back().duplicate(true)
	outcome.erase("probabilities")
	outcome.erase("model_probabilities")
	outcome["game_minute"] = glade.world.minute
	decisions.append(outcome)

func _collect_thoughts() -> void:
	for actor in glade.world.cast:
		var text := str(actor.thought)
		if text.is_empty():
			continue
		var seen: Array = thoughts.get(actor.id, [])
		if seen.is_empty() or seen.back() != text:
			seen.append(text)
			thoughts[actor.id] = seen

func _write_report() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	var applied := 0
	var refused := 0
	var failed := 0
	var latencies: Array[int] = []
	var picks := {}
	for outcome in decisions:
		match str(outcome.get("result", "")):
			"failed":
				failed += 1
			_:
				if bool(outcome.get("applied", false)):
					applied += 1
				else:
					refused += 1
		latencies.append(int(outcome.get("latency_ms", 0)))
		var key := str(outcome.get("action", outcome.get("chosen", "?")))
		picks[key] = int(picks.get(key, 0)) + 1
	latencies.sort()
	var events: Array = []
	for event: Dictionary in glade.world.events:
		events.append(str(event.get("text", "")))
	var report := {
		"real_seconds": (Time.get_ticks_msec() - started_ms) / 1000.0,
		"game_minutes": glade.world.minute - started_minute,
		"decisions": decisions.size(), "applied": applied, "refused": refused, "failed": failed,
		"latency_p50_ms": latencies[latencies.size() / 2] if not latencies.is_empty() else 0,
		"picks": picks, "thoughts": thoughts, "recent_events": events,
		"goal_history": glade.world.goal_history.capture() if glade.world.goal_history != null else {},
		"decision_log": decisions,
	}
	var file := FileAccess.open(OUT_DIR.path_join("report.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify(report, "\t"))
	file.close()
	print("Decisions %d: applied %d, refused %d, failed %d; p50 %d ms; %d game minutes" % [
		decisions.size(), applied, refused, failed, report.latency_p50_ms, report.game_minutes])
	var thought_count := 0
	for id: String in thoughts:
		thought_count += (thoughts[id] as Array).size()
	print("Thoughts written: %d across %d residents" % [thought_count, thoughts.size()])
