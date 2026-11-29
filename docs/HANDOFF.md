# Session handoff (2026-11-29)

Read this first, then TODO.md. Local `main` is ahead of `origin`; nothing pushed. Full smoke suite green at the last full run (98+ tests; run `powershell -File tools/run_smoke.ps1`, about nine minutes).

## Done this session (all committed)
- Moodlets: damp, warmth, unease (near Wolfy / night away), homesickness, boredom, contentment, as bars, saves and model context (`NeedsTraits.MOODLETS`, kept out of `NEEDS` so the goal ledger vocabulary is unchanged).
- Inventory as two slots beside the resident name; Inventory tab gone.
- Character schedules removed (tab, hints, time-of-day action gating); `no_schedule_smoke` replaces the old schedule test.
- "About" HUD button with the cast carousel (`scripts/cast_carousel.gd`, `resources/cast_bios.json` generated from characters.md).
- Wolfy as menace: context note per resident (also now reaches the prompt) and unease near him.
- Goal ledger wired in: shortlist in each resident's context and prompt, ledger ids accepted through `validate_proposal`, progress saved. Not yet tried with a live model; the flat action list still sits beside it.
- Resident portraits share one canvas and ground line.

## Next
- Remove Himp: follow [himp-removal-plan.md](knowledge/himp-removal-plan.md), stage 1 first (villagers as residents; same 96x128 sheet format as `art/himp.png`; homes need homestead landmarks and `WANDERLUST_HOME_TARGETS` entries; the portrait row needs to scale to 19 residents).
- Blocked on Kevin: front-view portraits for Scratchy, Wolfy, Rowan (art), logs pile reskin and other art items, water and forest-floor look, cow, curiosity moodlet signal.
- Needs GPU or downloads: #225 decision-model benchmark (build llama.cpp for CUDA arch 61).
- Look at the new UI in the running game (carousel layout, inventory slots, 11 need bars): only smoke-tested so far.

## Gotchas
- Editing files with python on Windows: open with `encoding="utf-8", newline=""` or the `×` and other non-ASCII characters get mangled (broke three tests once).
- Test files for the shell: write long scripts with the Write tool; heredocs with unbalanced apostrophes break the Bash tool.

---

# Session handoff (2026-11-28, late)

Read this first, then TODO.md. Local `main` is at the commit that adds this note; nothing pushed.

## Done this session
- Full smoke suite: 95 passed, 0 failed (after the needs/context/benchmark merges plus the equal-bars change). The "not verified" note below is resolved.
- Equal-sized need bars on the Stats tab (hunger is now one row like the rest; level words in each bar's tooltip). `hunger_label`/`hunger_bar` still exist, pointing at the hunger row.
- Kevin's decisions recorded in TODO: remove Himp (and hut and garden; gardens per homestead sized to family), no central village (root-fall becomes a lantern-lit commons with terrace, seating, rain shelter and huge mossy root art), cast names and concept art approved, villagers in any order (phase for testing), all seven moodlets approved, Wolfy as the menace (fox and owl stay friends), "About the characters" carousel button, mailbox recipient choice.
- Cast contact sheet for review: `.development/cast-review/cast_sheet.png` (ignored folder).

## Next
- 2026-11-29: focused session with Kevin on the water / large-scene art approach.
- Moodlets slice: extend `scripts/needs_traits.gd` (data-driven: NEEDS, STORED_NEEDS, rates, START_VALUES, NEED_WORDS), feed signals from `world.gd` tick (~line 759), add rows to the Stats grid in `glade.gd` (the loop list near the "Needs" grid), extend `needs_traits_smoke.gd`. Easiest first: damp (rain), warmth (night/season/shelter); then safety (needs Wolfy proximity), homesickness, boredom, curiosity, contentment.
- Removing Himp touches many tests that use `world.cast[0]` / `"himp"` replies; plan that migration.

---

# Session handoff (2026-11-28, end of the parallel-agents session)

Read this first in the next session, then TODO.md. Everything below is committed on local `main`; nothing is pushed.

## State
- All agent work is merged onto `main` by cherry-pick: smoke-test triage (all previously failing tests fixed), #231 thought freshness, tree sprite chooser (#201), goal ledger data layer, needs and Big Five slice, context facts, #225 benchmark harness, spread-out homesteads, variant-k animal sheets, regenerated village sprites, research notes (decision models, seamless tiles).
- **Not verified yet:** a full smoke suite run after the last three merges (needs/traits, context facts, benchmark harness; each passed its own tests, and context facts was spot-checked on main). First job next session: `powershell -File tools/run_smoke.ps1` and fix any interaction failures between those slices (all three touch `scripts/world.gd` context building).
- Agent worktrees under `.claude/worktrees/agent-*` and their `worktree-agent-*` branches are no longer needed; clean them up (`git worktree list`, `git worktree remove`, `git branch -D`).
- `origin/main` has a GitHub merge commit (PR #1) that local `main` lacks; content is the same. Merge before the next push. Push only when Kevin asks.

## GPU and processes
- Ollama (two `ollama` processes) was running at the end, possibly started by an accidental `start-local-qwen-game.cmd` launch; GPU memory was about 6.2 of 8 GB. If sprite generation or benchmarks hit out-of-memory, stop Ollama first.

## Waiting on Kevin
- Focused session on the water / large-scene art approach (TODO "Brainstorm seamless tiles"); decided so far: swatch fill OK, organic pond outline OK, baked frame animations, downloads OK with licences logged in docs/THIRD-PARTY.md.
- Review: trait-bias table and open questions in docs/knowledge/goal-ledger.md; decay rates and villager trait proposals in docs/knowledge/needs-and-traits.md; 42 draft gold cases in tools/decision_bench/gold_scenarios.json; weak village picks in art/village/PICKS.md (house_mossback skipped).
- Confirm: gold-name marker for fresh thoughts (#231); resident card width 482 px; tree chooser per-slot folders and the empty "No candidates yet" menu.
- New requests recorded in TODO: remove schedules, inventory as two slots beside the name, equal-sized moodlet bars plus proposed new moodlets.

## Next work that needs no decision
- #225: build llama.cpp for CUDA arch 61 (download allowed; log it in THIRD-PARTY.md), requantize the Zeph Jeff GGUF, then run `tools/decision_bench/run_bench.py` per the "Benchmark harness" section of docs/knowledge/decision-model-research.md when the GPU is free.
- Wire the goal ledger into the prompt (integration point in goal-ledger.md) using `world.need_values()` / `world.trait_ratings()`.

## Lessons for running agents
- Agent worktrees were cut from an old commit (7d2c386), 55 commits behind `main`. Tell every worktree agent to `git reset --hard main` first.
- `tools/run_smoke.ps1` uses one scratch APPDATA per checkout folder name; parallel runs in the same folder still collide.
