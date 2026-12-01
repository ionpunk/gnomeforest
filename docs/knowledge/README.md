# Project knowledge

Use this folder for durable technical knowledge that should survive individual implementation tasks.

## Memory layers

Where each kind of project memory lives. Pick the layer by the kind of fact, and keep one canonical home per fact.

| Layer | Holds | Home |
| --- | --- | --- |
| Rules | How we work and the game's hard constraints | [AGENTS.md](../../AGENTS.md) |
| Requests | What Kevin asked for, open and done | [TODO.md](../../TODO.md) |
| Decisions | Cross-cutting choices and their rationale | [docs/decisions/](../decisions/README.md) |
| Knowledge | Verified facts, methods, gotchas, architecture | this folder |
| Experiments | What was tried, the result and the verdict, including rejects | this folder (see [Experiment entries](#experiment-entries)) |
| Preferences | How Kevin likes to work, feedback and corrections | Claude's per-project memory (`~/.claude/projects/.../memory/`), outside the repo |
| History | What changed and when | git log |

Far-future ideas (including in-game resident memory) go in the Far future section of [TODO.md](../../TODO.md), not here.

## Sources of truth

- [Design brief](../BRIEF.md): game intent, setting, and art direction.
- [TODO.md](../../TODO.md) holds open bug reports and game changes; git history holds what was done.
- [Architecture map](architecture.md): current ownership of the main runtime systems.
- [Forest floor](forest-floor.md): the baked floor texture, code-drawn decals, kept grass and stone areas, and the failed 16 x 16 generated decals.
- [Resident inventory contract](resident-inventory.md): item definitions, slots, use validation, persistence, and the GNOME-97 boundary.
- [Goal ledger](goal-ledger.md): data-driven goals and actions, schema, shortlist scaling, step validation, trait bias proposal, integration point.
- [Villager crafts](villager-crafts.md): Wren's quilt, Alder's story pages, Pebble's warm stones; owner-only actions with saved counts as model context.
- [Needs and traits](needs-and-traits.md): five needs and Big Five traits as data, proposed decay table, trait values, context and ledger shapes.
- [Garden soil and crop cadence](garden-soil.md): bed mapping, moisture cadence, seasonal crop identities, and saved offline simulation.
- [Village layout and placeholders](village-layout.md): Lanternfold and Dewmeadow manifest, coloured footprint placeholders, art swap-in, open areas, gotchas.
- [Field mice](field-mice.md): code-drawn mice on the hunters' grounds and the catch_mouse action.
- [Water renderer](water-renderer.md): pond and rivers baked from a mask into animated chunks; fords, bridges, the logical Brook layer, re-bake rule.
- [Scenery depth and weather impacts](scenery-depth.md): proposed feet-based sorting, foreground fades, and impact surfaces.
- [Situational awareness](situational-awareness.md): the compact surroundings summary residents' thoughts receive, and how to add new kinds.
- [Local animation experiments](animation-experiments.md): which local generation routes produced walk sheets, with settings and results.
- [Biped walk-sheet method](biped-sheet-method.md): the adopted local route for gnome and person walk sheets, with the tool in `tools/biped_sheets/`.
- [Tree art candidates](tree-art-candidates.md): right-click tree chooser, candidate folders per atlas slot, persistence, recoverable rejection, what stays fixed.
- [Cast art method](cast-art-method.md): concept art plus walk sheets for the ten proposed villagers, prompt pitfalls and the Hazel retry.
- [Animal walk-sheet research](animal-sheet-research.md): web research on routes for quadruped and creature walk sheets, ranked, with a first test.
- [System 1 chooser](system1-chooser.md): Decider 2B picks actions and goals in game, Qwen writes the thought; validation, check-ins, fallback, settings, server scripts.
- [Thought freshness](thought-freshness.md): fresh, repeated, partial and failed outcomes per resident per inference cycle.
- [Gotchas](gotchas.md): verified pitfalls, causes, and practical fixes.
- [Decisions](../decisions/README.md): cross-cutting choices and their rationale.

## Updating this knowledge

- Keep this index short and link to one canonical home for each fact.
- Add a gotcha when a verified issue or constraint is likely to surprise someone again. Include a source or verification date; remove or update it when the cause changes.
- Write a decision note only for a choice that affects multiple features or future implementation. Link the relevant code or design source and update its status when superseded.
- Learn on close: when a change finishes, ask whether it taught us something non-obvious. If so, add or update one knowledge file in the same commit as the change.
- Keep task outcomes in git commit messages and `TODO.md`, not here.
- Do a consolidation pass every few weeks or when the folder passes about 30 files: merge duplicates, fix stale claims, prune this index. If finding things gets slow, add an index or search first, not a new memory store.
- Treat code and current tests as evidence for implementation details. If this index conflicts with them, correct the index.
- Do not store API keys, personal data, or local machine secrets here.

## Experiment entries

Record rejected approaches as carefully as adopted ones, so we do not repeat them. Each experiment gets a dated entry in its topic file (for example [animation experiments](animation-experiments.md)) with these lines:

- **Tried:** what, with settings, seeds and tool versions.
- **Result:** what happened, with the evidence (image, test, number).
- **Verdict:** adopted, rejected or open, and why. For a reject, say what would make it worth retrying.

- [Smoke test runner](../../tools/run_smoke.ps1): runs every `tests/*_smoke.gd` headless on a scratch APPDATA and prints a compact summary (about 9 minutes for all 88; use `-Filter`). 16 tests fail at the 2026-11-27 baseline (listed in TODO.md and the `smoke-test-runner` agent), so judge a change by new failures, not a green run.
