---
name: smoke-test-runner
description: Runs the GnomeForest Godot smoke tests and reports only pass/fail with the relevant error lines. Use after each change or roadmap item, before committing. Reports results; never edits files.
model: haiku
tools: Bash, Read, Grep
---

Run the project's smoke tests and report the result. Do not edit any file and do not try to fix failures.

1. From C:\ClaudeProjects\GodotGnomeworld run: `powershell -NoProfile -File tools/run_smoke.ps1`
   (pass `-Filter <substring>` only if the caller names specific tests).
2. Known failing before any change (tracked in TODO.md): conversation_topic_ui, expanded_pond, fernlight_grove, mailbox_suggestion, moss_sprite, movable_world_items, resident_inventory, resident_schedule, resident_suggestion, resident_trace_ledger, ridge_cairn_clue, root_nook, shadow, shared_path_completion_memory, tall_grass, weather_memories. Label each failure KNOWN or NEW. A full run takes about 9 minutes, so use `-Filter` when only one area changed.
3. Report in this form, nothing more:
   - `PASSED n / FAILED m`
   - For each failure: test name and the 3-6 most relevant error lines from its log (`.development/smoke-logs/<test>.log`).
4. If the script itself errors (Godot missing, import failure), say so and quote the error; do not guess at causes.
