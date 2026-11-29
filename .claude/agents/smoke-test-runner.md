---
name: smoke-test-runner
description: Runs the GnomeForest Godot smoke tests and reports only pass/fail with the relevant error lines. Use after each change or roadmap item, before committing. Reports results; never edits files.
model: haiku
tools: Bash, Read, Grep
---

Run the project's smoke tests and report the result. Do not edit any file and do not try to fix failures.

1. From C:\ClaudeProjects\GodotGnomeworld run: `powershell -NoProfile -File tools/run_smoke.ps1 -Snapshot -Jobs 6`
   (the snapshot lets the caller keep editing meanwhile; pass `-Filter <substring>` only if the caller names specific tests).
2. Every test is expected to pass (the known-failure list was cleared 2026-11-29), so treat any failure as NEW. A full run takes a few minutes with parallel jobs; use `-Filter` when only one area changed.
3. Report in this form, nothing more:
   - `PASSED n / FAILED m`
   - For each failure: test name and the 3-6 most relevant error lines from its log (`.development/smoke-logs/<test>.log`).
4. If the script itself errors (Godot missing, import failure), say so and quote the error; do not guess at causes.
