# TODO

Bug reports and game changes, recorded as they arrive. Newest first. Move finished items to Done with a one-line outcome. The items below were imported once on 2026-11-27 from the retired GitHub issues (numbers in parentheses, for reference only).

## Open


- [ ] **Remove character schedules** (Kevin 2026-11-28). All action comes from the decision engine / LLM, validated by the world. Remove the authored schedules and the Schedule tab; keep travel/pathing deterministic. Update the schedule smoke tests (resident_schedule, owl_schedule) to the new behaviour.
- [ ] **Inventory as two slots beside the name** (Kevin 2026-11-28). Remove the Inventory tab; show the two inventory slots as small squares next to the resident's name in the panel.
- [ ] **Equal-sized moodlet bars** (Kevin 2026-11-28). On the Stats tab, hunger must not be a bigger bar than thirst, fatigue, wanderlust and social; all statuses the same size. Propose more themed moodlets/statuses for Kevin (ideas to evaluate: warmth/cold, damp/wet from rain, comfort, fear/safety at night, curiosity, homesickness, contentment from tending things, boredom).

### Simulation plan (see [docs/PLAN.md](docs/PLAN.md))
Do in this order. Each slice keeps legacy saves loading and adds its own smoke test.
- [ ] **Goal ledger.** Goals defined as data (eligible actions, items, places, effects), validated by the world. Offer the model the ledger instead of a flat action list.
- [ ] **System 1 action model.** Pick the model and tick rate from the #225 evaluation. The model chooses every step of a goal. The world validates it. Never scripted.
- [ ] **Per-character mailbox.** A message becomes a goal via the LLM, from the ledger only. Replace the Himp-only letter post behavior.
- [ ] **Remove direct interactions.** Remove item moving and visitor acorn or keepsake placement. Keep camera, pause, observation, settings and debug-only dev tools.
- [ ] **More gnomes.** Kevin decided 2026-11-28: all ten Wild Deep villagers become inference-driven residents (see Far future cast item for the list). Still open: order of arrival and per-character personalities.

### Art and level design
- [ ] **Rebuild the garden clearing beside Himp's hut** (#219; replaces GnomeWorld's walkable soil terrain #195, which we dropped). Also redo the rain-fed garden moisture and radish work (GnomeWorld commit `eda928b`), which depended on that terrain. Move the garden to the left of the hut, using self-contained 32×32 garden-plot tiles. Remove the tree left of the hut and any plants in the footprint. Repair the paths right of the hut so they connect. Keep crop lifecycle, collision, navigation and saves working. Record any placeholder art and its intended reskin.
- [ ] **Reskin Himp's hut** (#220). Static 32 px pixel-art sprite via spritegen. Keep footprint, collision, depth sorting, entry points and lighting. Do after or together with the garden rebuild.
- [ ] **Reskin the logs pile** (#221). Original natural-looking logs sprite. Keep placement, footprint, collision and sorting.
- [ ] **Connect the upper river through the pond and reskin its shoreline** (#137). A continuous watercourse from the upper edge (wider, faster rapids) into the pond, leaving as a calm one-tile channel to the map edge. New pond art with soft grass-to-shore blending. Keep the water mask, fish habitat, minimap and saves working.
  - Waiting on the seamless large-scene tiles brainstorm below (#218: four spritegen batches gave scenes or islands, not a pond that fits the mask).
- [ ] **Brainstorm seamless tiles for large scenes** (Kevin 2026-11-28). Find a good way to generate seamless tiles or tile sets for large features such as the pond and river shoreline, so they fit a mask and blend into grass. Compare options (procedural blending from the mask, tile sets via spritegen, removal-only edits, others) and bring a recommendation to Kevin. Research done 2026-11-28 ([report](docs/knowledge/seamless-large-scene-tiles.md)): recommends a mask-driven procedural renderer extending `glade_pond.gd`. Kevin 2026-11-28: generated swatches are allowed as fill; the pond outline may change to be more organic and thematic; downloads are fine (record licences in [THIRD-PARTY.md](docs/THIRD-PARTY.md)); rapids as baked frame cycles (see report). **Next: a focused session with Kevin on the overall approach before anyone builds it.**

- [ ] **Lanternfold sprites and wiring** (approved 2026-11-28, [docs/VILLAGE-PLAN.md](docs/VILLAGE-PLAN.md), [layout notes](docs/knowledge/village-layout.md)). Placeholders are in game. Open: the village-art session generates `art/village/<id>.png` (picks in `art/village/PICKS.md`); then foreground fade for tall buildings; routes and goal-ledger entries once the gnome residents and new animal species exist; check glade enrichment spots against the garden rebuild; connect the village brook to the pond (#137).

### Residents and UI
- [ ] **Standardize resident portraits and add front views** (#222). Same portrait canvas and framing for every resident in the list and details view. New front-view portraits for Scratchy, Wolfy and Rowan. No scaling above native pixels.

### Inference
- [ ] **Evaluate fast local decision models for resident actions** (#225). Compare Jeff-Qwen3.5-0.8B or Decider 2B against the Qwen3 4B baseline on serialized actions (hungry, resting and busy residents, world changes, failures). Measure latency and invalid proposals. Models and caches stay on F:, never C:. Download nothing without asking. Recommend replace, complement or skip. Change code only if the gain is clear. Kevin 2026-11-28: research the best decider for the GTX 1080 first (Jeff and Decider are starting points), report in `docs/knowledge/decision-model-research.md`, then ask before downloading. Downloaded 2026-11-28 with Kevin's OK (8.5 GB, checksums verified) to `F:\GnomeWorld\models\decision\`: Decider 2B Q4_K_M + Q8_0, Jeff (official `mstrasser/jeff-base` safetensors + Zeph BF16 GGUF; the `jeff-base-gguf` repo is private), Qwen3.5-2B Q4_K_M, LFM2.5-1.2B Q4_K_M. Next: benchmark when the GPU is free of sprite work.

## Far future

Loft goals, not scheduled.

- [ ] **In-game resident memory.** Residents remember events, people and places across sessions, shaping their thoughts and choices. Local inference only, validated against the world, saved with the grove. Needs design decisions first.
- [ ] **Add the Wild Deep cast to the game.** Ten villagers ([docs/characters.md](docs/characters.md)): Grum Ashbark, Alder Quill, Tobias Mossback, Marigold Burrowes, Wren Cobblestitch, Hazel Underhill, Pebble Ashbark, Fen Quill, Posy Burrowes, Juni Cobblestitch. Sheets are imported in `art/villagers/` (sourced in `art/SOURCES.md`); concept art in `docs/concept/cast/`. Needs: Kevin to approve names, the Lanternfold setting and which residents come first (suggested: Alder, Hazel, Fen, Juni); a resident definition with attributes, schedule and inference context per character; portraits; spawn and navigation in the glade or a village map; relationships between them; inference-driven thoughts only, no scripted routines. Mirrored right rows are fine.

## Done

- [x] 2026-11-28 Needs and Big Five (slice 1): thirst, fatigue, social beside hunger, wanderlust derived from the existing clock; decay table and villager trait proposals in [needs-and-traits.md](docs/knowledge/needs-and-traits.md) for Kevin to tune. Open questions there: drink action for thirst, extraversion scaling social, fatigue day length.
- [x] 2026-11-28 More context facts: neighbours, recent signs, sky changes, ripe food and crops in `surroundings` ([situational-awareness.md](docs/knowledge/situational-awareness.md)); `context_facts_smoke`.
- [x] 2026-11-28 #225 benchmark harness: `tools/decision_bench/` (262 captured prompts, 42 draft gold cases for Kevin to review, runner with 7 backends, dry-run passes). Needs llama.cpp built for CUDA arch 61 (download) before a real run.
- [x] 2026-11-28 Village sprite regen: new picks for schoolroom stump, bakehouse, pickaxe rack, slab stack, stick fort, crate stack (several still weak, see `art/village/PICKS.md`); house_mossback kept, needs a different framing.
- [x] 2026-11-28 Smoke-test triage finished: every failing test was stale against current behaviour (distance-paced travel, tweened minimap, foreground-sorted root nook, ready-to-decide gate, new residents), plus one real bug (seasonal accents on tall grass) and the resident card width. habitat_residents now uses a per-run save folder. Follow-up idea: a deterministic clock for reopen catch-up tests.
- [x] 2026-11-28 Tree sprite chooser (#201): right-click a tree to pick between candidates in `art/trees/candidates/<kind>/` (kind = atlas slot), choice kept in `user://tree_art_choices.json`; "Reject look" moves the file to `rejected/` after confirming. No tree candidates exist yet. Kevin to decide: per-slot or per-tree folders, and whether an empty menu should show.
- [x] 2026-11-28 Resident smoke tests fixed (suggestion, mailbox, inventory, schedule, trace ledger): tests updated for the ready-to-decide gate; resident card widened from 410 to 482 px so all six tabs are reachable (Kevin to confirm).
- [x] 2026-11-28 Goal ledger data layer: `scripts/goal_ledger.gd`, six goals in `resources/goals/core/`, shortlist of 8 per resident, scales to 500+ goals; not wired into the prompt yet. Trait-bias table and open questions in [goal-ledger.md](docs/knowledge/goal-ledger.md) for Kevin.
- [x] 2026-11-28 Variant-k animal walk sheets in game for all seven animals (rabbit, hedgehog, frog, owl, Scratchy, Wolfy, Rowan), fitted to the ground row by `tools/animal_sheets/fit_to_game.py`. Scratchy, Wolfy and Rowan now walk instead of sliding a single pose. Old art in git history and `.development/animal-art-backup-2026-11-28/`.
- [x] 2026-11-28 Thought freshness (#231): each inference cycle marks residents fresh, repeated, partial or failed (portrait tooltip, gold name when fresh, a muted line under the thought, a tag in the trace). `thought_freshness_smoke` checks it. Kevin to confirm the gold-name marker and that a kept first answer shows as partial.
- [x] 2026-11-28 Homesteads spread across the map: Ashbark north, Quill in Fernlight, Underhill south-east, Burrowes south-west, only Mossback and Cobblestitch on the brook; each clearing has forest between it and the next. `village_layout_smoke` checks the spacing. (`resident_navigation_smoke` save/reopen check already failed before this.)
- [x] 2026-11-28 Biped sheet adoption closed: the Wild Deep cast sheets in `art/villagers/` cover the gnomes; the method stays in `tools/biped_sheets/` for new ones.
- [x] 2026-11-28 Plan decisions: keep two inventory slots, Big Five as integers out of 5, needs hunger/thirst/fatigue/wanderlust/social, goal ledger starts with six goals but is designed for a very large ledger.
- [x] 2026-11-28 Build revision label (#230): small `build <hash>` in the bottom-left corner, read live from `.git`, else the `build_revision.txt` stamp that `play.ps1` writes at launch, else `build unknown`. `build_revision_smoke` checks it.
- [x] 2026-11-28 Verified already done: cloud API key in Windows Credential Manager (#107, `credential_store_smoke` passes); Cloud / Local / Unavailable indicator with Cloud-to-Local fallback (#117, `inference_availability_smoke` passes); cat, wolf and owl residents (#12: Scratchy, Wolfy and the owl are in game with sprite, home and tests; the `habitat_residents` failure is tracked under the smoke triage item).

- [x] **Dispersed homesteads and sprite chooser (2026-11-28).** Lanternfold is now separate family clearings in the forest, not one village block (see [plan revision](docs/VILLAGE-PLAN.md)). Right-click a village sprite in game to choose between its candidates (art session exports them to `art/village/candidates/`; choice kept in `user://village_art_choices.json`).

- [x] 2026-11-28 Lanternfold and Dewmeadow placeholders: manifest-driven coloured footprints for 127 props (6 homesteads, commons, glade, animal habitats), walkable lanes, brook with bridge, two minimap regions, art swap-in by dropping `art/village/<id>.png`; `village_layout_smoke` checks it.
- [x] 2026-11-27 Project memory system: memory layers map and experiment-entry format in the knowledge README, learn-on-close and negative-results rules in AGENTS.md, preference memory seeded.
- [x] 2026-11-27 Biped walk-sheet route (Klein + 4-walk LoRA) adopted and saved as `tools/biped_sheets/` with a method note; quadruped routes judged not good enough.
- [x] 2026-11-27 Situational awareness redesign: compact `surroundings` summary (density words plus close-by notable things) with registered sources, replacing per-object lists. 4 live cycles with 9 residents applied 35 of 35 asked thoughts.
- [x] 2026-11-27 Reinstated GnomeWorld commits: sprite regeneration, scenery depth, travel pace, camera, drizzle surfaces, tree spacing, scenery audio, tall-grass rustle, Scratchy/Wolfy/Rowan, wanderlust. Skipped: garden soil terrain, rain-fed garden, and every thought-system commit (#229 thoughts-only, prompt, trace and diagnostics).
- [x] 2026-11-27 Repeated thoughts: the brain re-asks up to twice for residents whose reply repeated an earlier thought. The retry hides old thoughts, because the 4B model copies anything it sees. It keeps the first answer if a retry fails. A 12-cycle live Qwen3 4B run applied 70 of 70 asked thoughts. The game also keeps a thought whole when only part of it is new. Sampling variety now actually applies. Apostrophe variants no longer count as new text.
- [x] 2026-11-27 Thoughts sanity check: confirmed model replies are parsed and applied correctly. Added local sampling variety (temperature, penalties, seed) and a grounded `notice_this_time` hint per resident.
- [x] 2026-11-27 Project cleanup: removed the autonomous development loop, GitHub tracking and stale artifacts.
