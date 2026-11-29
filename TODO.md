# TODO

Bug reports and game changes, recorded as they arrive. Newest first. Move finished items to Done with a one-line outcome. The items below were imported once on 2026-11-27 from the retired GitHub issues (numbers in parentheses, for reference only).

## Open

- [ ] **Smoke tests already failing on GnomeWorld's latest code, and here:** `expanded_pond`, `fernlight_grove`, `moss_sprite`, `root_nook`, `shadow` (headline: new residents and shared timing), plus `tall_grass`, `conversation_topic_ui`. Failing here and before our merges: `mailbox_suggestion`, `movable_world_items`, `resident_inventory`, `resident_schedule`, `resident_suggestion`, `resident_trace_ledger`, `ridge_cairn_clue`, `shared_path_completion_memory`, `weather_memories`, `habitat_residents`. Triage and fix or retire.
- [ ] **`resident_suggestion_smoke` already fails** (invalid goals, self/unknown/non-resident companion checks). Failing before the 2026-11-27 thought changes; investigate.
- [ ] **More context facts for thoughts.** Surroundings now give density words and close-by things ([docs](docs/knowledge/situational-awareness.md)). Still thin: events, weather changes, neighbours' activity, items. Add each as an awareness source or context field. Re-run the live cycle check after.

### Simulation plan (see [docs/PLAN.md](docs/PLAN.md))
Do in this order. Each slice keeps legacy saves loading and adds its own smoke test.
- [ ] **Needs and Big Five traits.** Add thirst, fatigue, wanderlust and social need beside hunger, and Big Five traits (integers out of 5) per resident. Surface both in the resident panel and the model context. Propose decay rates and a trait-to-goal bias table for Kevin to tune and review.
- [ ] **Goal ledger.** Goals defined as data (eligible actions, items, places, effects), validated by the world. Offer the model the ledger instead of a flat action list.
- [ ] **System 1 action model.** Pick the model and tick rate from the #225 evaluation. The model chooses every step of a goal. The world validates it. Never scripted.
- [ ] **Per-character mailbox.** A message becomes a goal via the LLM, from the ledger only. Replace the Himp-only letter post behavior.
- [ ] **Remove direct interactions.** Remove item moving and visitor acorn or keepsake placement. Keep camera, pause, observation, settings and debug-only dev tools.
- [ ] **More gnomes.** Kevin decided 2026-11-28: all ten Wild Deep villagers become inference-driven residents (see Far future cast item for the list). Still open: order of arrival and per-character personalities.

### Art and level design
- [ ] **Animals walk sheets (quadrupeds, owl, etc.).** Best route found 2026-11-28: Godot 3D line guide into SDXL + Pixel Art XL scribble ControlNet ([results](docs/knowledge/animal-sheet-research.md)). Candidate sets generated for all seven animals; Kevin chose C1 (Godot primitives) and an optimised round is on `.development/anim-experiments/report/c1_optimised.html`; Kevin adopted variant k as the C1 default; tool is `tools/animal_sheets/`. Kevin reviewing the seven k sheets before import (2026-11-28). Sheets are not yet imported into `art/`. Then move the renderer and scripts into `tools/` if adopted. Mirrored right rows are fine.
- [ ] **Rebuild the garden clearing beside Himp's hut** (#219; replaces GnomeWorld's walkable soil terrain #195, which we dropped). Also redo the rain-fed garden moisture and radish work (GnomeWorld commit `eda928b`), which depended on that terrain. Move the garden to the left of the hut, using self-contained 32×32 garden-plot tiles. Remove the tree left of the hut and any plants in the footprint. Repair the paths right of the hut so they connect. Keep crop lifecycle, collision, navigation and saves working. Record any placeholder art and its intended reskin.
- [ ] **Reskin Himp's hut** (#220). Static 32 px pixel-art sprite via spritegen. Keep footprint, collision, depth sorting, entry points and lighting. Do after or together with the garden rebuild.
- [ ] **Reskin the logs pile** (#221). Original natural-looking logs sprite. Keep placement, footprint, collision and sorting.
- [ ] **Connect the upper river through the pond and reskin its shoreline** (#137). A continuous watercourse from the upper edge (wider, faster rapids) into the pond, leaving as a calm one-tile channel to the map edge. New pond art with soft grass-to-shore blending. Keep the water mask, fish habitat, minimap and saves working.
  - Waiting on the seamless large-scene tiles brainstorm below (#218: four spritegen batches gave scenes or islands, not a pond that fits the mask).
- [ ] **Brainstorm seamless tiles for large scenes** (Kevin 2026-11-28). Find a good way to generate seamless tiles or tile sets for large features such as the pond and river shoreline, so they fit a mask and blend into grass. Compare options (procedural blending from the mask, tile sets via spritegen, removal-only edits, others) and bring a recommendation to Kevin.

- [ ] **Lanternfold sprites and wiring** (approved 2026-11-28, [docs/VILLAGE-PLAN.md](docs/VILLAGE-PLAN.md), [layout notes](docs/knowledge/village-layout.md)). Placeholders are in game. Open: the village-art session generates `art/village/<id>.png` (picks in `art/village/PICKS.md`); then foreground fade for tall buildings; routes and goal-ledger entries once the gnome residents and new animal species exist; check glade enrichment spots against the garden rebuild; connect the village brook to the pond (#137).

### Residents and UI
- [ ] **Standardize resident portraits and add front views** (#222). Same portrait canvas and framing for every resident in the list and details view. New front-view portraits for Scratchy, Wolfy and Rowan. No scaling above native pixels.
- [ ] **Browse, choose and prune tree sprite candidates in game** (#201). Right-click a tree to see the candidate sprites from its art-concepts folder. Pick one (remembered across restarts) or delete rejected candidates. Handle trees with no folder or candidates, and deleting the selected one. Placement and footprints do not change.

### Inference
- [ ] **Make live resident thought updates visible during play** (#231). The ten-cycle smoke showed most cycles produce no new thoughts because the model repeats itself. During normal play, show which residents received a fresh thought and distinguish "valid but repeated" from "request failed". Never invent fallback thoughts. Add UI and inference checks for fresh, repeated, partial and failed replies.
- [ ] **Evaluate fast local decision models for resident actions** (#225). Compare Jeff-Qwen3.5-0.8B or Decider 2B against the Qwen3 4B baseline on serialized actions (hungry, resting and busy residents, world changes, failures). Measure latency and invalid proposals. Models and caches stay on F:, never C:. Download nothing without asking. Recommend replace, complement or skip. Change code only if the gain is clear. Kevin 2026-11-28: research the best decider for the GTX 1080 first (Jeff and Decider are starting points), report in `docs/knowledge/decision-model-research.md`, then ask before downloading.

## Far future

Loft goals, not scheduled.

- [ ] **In-game resident memory.** Residents remember events, people and places across sessions, shaping their thoughts and choices. Local inference only, validated against the world, saved with the grove. Needs design decisions first.
- [ ] **Add the Wild Deep cast to the game.** Ten villagers ([docs/characters.md](docs/characters.md)): Grum Ashbark, Alder Quill, Tobias Mossback, Marigold Burrowes, Wren Cobblestitch, Hazel Underhill, Pebble Ashbark, Fen Quill, Posy Burrowes, Juni Cobblestitch. Sheets are imported in `art/villagers/` (sourced in `art/SOURCES.md`); concept art in `docs/concept/cast/`. Needs: Kevin to approve names, the Lanternfold setting and which residents come first (suggested: Alder, Hazel, Fen, Juni); a resident definition with attributes, schedule and inference context per character; portraits; spawn and navigation in the glade or a village map; relationships between them; inference-driven thoughts only, no scripted routines. Mirrored right rows are fine.

## Done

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
