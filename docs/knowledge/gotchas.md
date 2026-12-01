# Verified gotchas

This list contains recurring constraints, not a log of every failed command. Check the linked source before applying a workaround; entries can go stale as the project changes.

## Inference and gameplay

- **Resident behavior is inference-driven.** Keep the game available offline for visitor controls, observation, world management, and saves, but do not add authored resident work routines or thought pools as a fallback. Configured local/cloud model output may propose thoughts and actions; `world.gd` validates actions against current state. When inference is unavailable, report that state and do not invent resident decisions. See [AGENTS.md](../../AGENTS.md), [the design brief](../BRIEF.md), `scripts/world.gd`, and `scripts/brain.gd`.
- **Cloud keys stay out of game data.** On Windows, remembering a Cloud key is optional and uses Credential Manager; otherwise it stays in memory for the session. Never serialize it into settings or world saves, or expose it in logs or traces. See [ADR-002](../decisions/ADR-002-session-credentials.md).

## Rendering and presentation

- **Tiny SDXL latent grids can yield color blobs.** On the installed workflow, 32 × 32 and 64 × 64 renders use 4 × 4 and 8 × 8 latent grids. If a direct render is unusable, select a subject from a larger ComfyUI source and downsample to the final canvas. **NEVER ENLARGE PIXEL GRAPHICS.** Verified in GNOME-125 on November 22, 2026. [Local sprite workflow](../FOREST-SPRITES.md)
- **The game renders at 2.6× zoom, so shadows must be authored in native pixels.** `GladeCamera` zooms 2.6 in the supported 1200 × 760 and 1600 × 900 windows. A smooth `GradientTexture2D` contact shadow is stretched into a large, faint blurred patch that reads as no shadow at all; the prop art, by contrast, bakes crisp stepped shadows into its atlas. Author small stepped-alpha textures with `TEXTURE_FILTER_NEAREST` and keep the core near 0.5 alpha to match the props. Verified November 22, 2026 in `scripts/resident.gd` and `tests/shadow_smoke.gd`.
- **`z_index = -1` on a child sprite does not reliably draw it under its parent.** In a `y_sort_enabled` branch the child rendered over the `AnimatedSprite2D` frame. Use `show_behind_parent = true` for ground shadows and similar underlays. Verified November 22, 2026 in `scripts/resident.gd`.

## World and saves

- **World layout spans terrain and simulation.** A landmark or route change can affect drawn tiles, walkability, pathfinding, and saved resident coordinates. Review `scripts/world.gd`, `scripts/glade_terrain.gd`, and route props together when changing map coordinates.
- **Save files are alternating slots.** `scripts/journal.gd` selects the newest parseable slot with the current save version. When changing persisted fields, inspect the load defaults and add a legacy-save smoke case for missing fields; do not assume a version mismatch migrates automatically.

## Environment evidence

- **HTTPS has an environment-specific open check.** The November 20, 2026 onboarding audit records a Windows root certificate-store diagnostic, and cloud inference has not been verified end to end in this checkout. Recheck with the configured provider before attributing a TLS failure to game logic. See [ONBOARDING.md](../ONBOARDING.md#evidence-and-next-goal).

## Two smoke runs at once corrupt each other (2026-12-01)

`tools/run_smoke.ps1 -Snapshot` always uses the same snapshot folder and the same per-worker scratch APPDATA folders (`%TEMP%\gnome-test-gnome-snapshot-...-N`). Two runs started close together (for example two smoke-test-runner subagents) share saves and the snapshot, and produce failures that look real (old `himp` keys, missing garden fields). Start one full run at a time and wait for its summary; rerun a suspicious failure alone with `-Filter`. `thought_retry_smoke` can also fail under heavy parallel load (its local fixture server misses the request) and passes alone.

## Backslash line continuations vanish through the agent shell (2026-12-01)

Editing GDScript through a Bash heredoc that contains `\` followed by a newline loses both characters: the continued line is joined with tabs (`... and x 			and y`). GDScript still parses it, which is why some old lines in `world.gd` look like that. Write edit scripts to a file with the Write tool, or use parentheses instead of `\` continuations.
