# TODO

Bug reports and game changes, recorded as they arrive. Newest first. Move finished items to Done with a one-line outcome. The items below were imported once on 2026-11-27 from the retired GitHub issues (numbers in parentheses, for reference only).

## Open

- [ ] **Smoke tests already failing on GnomeWorld's latest code, and here:** `expanded_pond`, `fernlight_grove`, `moss_sprite`, `root_nook`, `shadow` (headline: new residents and shared timing), plus `tall_grass`, `conversation_topic_ui`. Failing here and before our merges: `mailbox_suggestion`, `movable_world_items`, `resident_inventory`, `resident_schedule`, `resident_suggestion`, `resident_trace_ledger`, `ridge_cairn_clue`, `shared_path_completion_memory`, `weather_memories`, `habitat_residents`. Triage and fix or retire.
- [ ] **`resident_suggestion_smoke` already fails** (invalid goals, self/unknown/non-resident companion checks). Failing before the 2026-11-27 thought changes; investigate.
- [ ] **More context facts for thoughts.** Surroundings now give density words and close-by things ([docs](docs/knowledge/situational-awareness.md)). Still thin: events, weather changes, neighbours' activity, items. Add each as an awareness source or context field. Re-run the live cycle check after.

### Simulation plan (see [docs/PLAN.md](docs/PLAN.md))
Do in this order. Each slice keeps legacy saves loading and adds its own smoke test.
- [ ] **Needs and Big Five traits.** Add thirst, fatigue, wanderlust and social need beside hunger, and Big Five fractions per resident. Surface both in the resident panel and the model context.
- [ ] **Goal ledger.** Goals defined as data (eligible actions, items, places, effects), validated by the world. Offer the model the ledger instead of a flat action list.
- [ ] **System 1 action model.** Pick the model and tick rate from the #225 evaluation. The model chooses every step of a goal. The world validates it. Never scripted.
- [ ] **Per-character mailbox.** A message becomes a goal via the LLM, from the ledger only. Replace the Himp-only letter post behavior.
- [ ] **Remove direct interactions.** Remove item moving and visitor acorn or keepsake placement. Keep camera, pause, observation, settings and debug-only dev tools.
- [ ] **More gnomes.** A small community with names, personalities and sprites. Needs your decisions first (see PLAN open questions).

### Art and level design
- [ ] **Animals walk sheets (quadrupeds, owl, etc.).** Best route found 2026-11-28: Godot 3D line guide into SDXL + Pixel Art XL scribble ControlNet ([results](docs/knowledge/animal-sheet-research.md)). Candidate sets generated for all seven animals; Kevin chose C1 (Godot primitives) and an optimised round is on `.development/anim-experiments/report/c1_optimised.html`; Kevin adopted variant k as the C1 default; tool is `tools/animal_sheets/`. Sheets are not yet imported into `art/`. Then move the renderer and scripts into `tools/` if adopted. Mirrored right rows are fine.
- [ ] **Adopt generated biped sheets into `art/`.** Method saved ([docs](docs/knowledge/biped-sheet-method.md), `tools/biped_sheets/`). Kevin to pick sheets and where gnomes are used.
- [ ] **Rebuild the garden clearing beside Himp's hut** (#219; replaces GnomeWorld's walkable soil terrain #195, which we dropped). Also redo the rain-fed garden moisture and radish work (GnomeWorld commit `eda928b`), which depended on that terrain. Move the garden to the left of the hut, using self-contained 32×32 garden-plot tiles. Remove the tree left of the hut and any plants in the footprint. Repair the paths right of the hut so they connect. Keep crop lifecycle, collision, navigation and saves working. Record any placeholder art and its intended reskin.
- [ ] **Reskin Himp's hut** (#220). Static 32 px pixel-art sprite via spritegen. Keep footprint, collision, depth sorting, entry points and lighting. Do after or together with the garden rebuild.
- [ ] **Reskin the logs pile** (#221). Original natural-looking logs sprite. Keep placement, footprint, collision and sorting.
- [ ] **Connect the upper river through the pond and reskin its shoreline** (#137). A continuous watercourse from the upper edge (wider, faster rapids) into the pond, leaving as a calm one-tile channel to the map edge. New pond art with soft grass-to-shore blending. Keep the water mask, fish habitat, minimap and saves working.
  - **Needs your decision (#218):** four spritegen batches produced scenes or islands, not a pond that fits the mask. Choose one path: (1) supply an isolated pond illustration; (2) allow removal-only edits to generated pixels; (3) approve a procedural or hand-authored shoreline.

- [ ] **Lanternfold sprites and wiring** (approved 2026-11-28, [docs/VILLAGE-PLAN.md](docs/VILLAGE-PLAN.md), [layout notes](docs/knowledge/village-layout.md)). Placeholders are in game. Open: the village-art session generates `art/village/<id>.png` (picks in `art/village/PICKS.md`); then foreground fade for tall buildings; routes and goal-ledger entries once the gnome residents and new animal species exist; check glade enrichment spots against the garden rebuild; connect the village brook to the pond (#137).

### Residents and UI
- [ ] **Standardize resident portraits and add front views** (#222). Same portrait canvas and framing for every resident in the list and details view. New front-view portraits for Scratchy, Wolfy and Rowan. No scaling above native pixels.
- [ ] **Browse, choose and prune tree sprite candidates in game** (#201). Right-click a tree to see the candidate sprites from its art-concepts folder. Pick one (remembered across restarts) or delete rejected candidates. Handle trees with no folder or candidates, and deleting the selected one. Placement and footprints do not change.
- [ ] **Show the running build's revision in-game** (#230). A small always-visible label with the first 7 characters of the commit. The old launcher fetched `origin/main`, which no longer exists. Redefine as the local `HEAD` short hash embedded at launch, with a fallback label for metadata-free builds.
- [ ] **Add the next forest residents** (#12). Cat, wolf and owl, one species per slice, each with sprite, profile, habitat and inference context. Scratchy, Wolfy and Rowan already appear in the code (`owl_resident.gd` etc.), so check what is actually missing before starting.

### Inference
- [ ] **Make live resident thought updates visible during play** (#231). The ten-cycle smoke showed most cycles produce no new thoughts because the model repeats itself. During normal play, show which residents received a fresh thought and distinguish "valid but repeated" from "request failed". Never invent fallback thoughts. Add UI and inference checks for fresh, repeated, partial and failed replies.
- [ ] **Evaluate fast local decision models for resident actions** (#225). Compare Jeff-Qwen3.5-0.8B or Decider 2B against the Qwen3 4B baseline on serialized actions (hungry, resting and busy residents, world changes, failures). Measure latency and invalid proposals. Models and caches stay on F:, never C:. Download nothing without asking. Recommend replace, complement or skip. Change code only if the gain is clear.
- [ ] **Persist cloud API keys in the OS credential store** (#107). Windows Credential Manager, restored into session memory on launch. `scripts/credential_store.gd` and its smoke test already exist, so verify whether this is done before doing more.
- [ ] **Show inference source and report when no model is available** (#117). A Cloud / Local / Unavailable indicator beside Dev tools, with fallback between configured sources and no scripted fallback. This was last in Review, so verify against the current game.

## Far future

Loft goals, not scheduled.

- [ ] **In-game resident memory.** Residents remember events, people and places across sessions, shaping their thoughts and choices. Local inference only, validated against the world, saved with the grove. Needs design decisions first.
- [ ] **Add the Wild Deep cast to the game.** Ten villagers ([docs/characters.md](docs/characters.md)): Grum Ashbark, Alder Quill, Tobias Mossback, Marigold Burrowes, Wren Cobblestitch, Hazel Underhill, Pebble Ashbark, Fen Quill, Posy Burrowes, Juni Cobblestitch. Sheets are imported in `art/villagers/` (sourced in `art/SOURCES.md`); concept art in `docs/concept/cast/`. Needs: Kevin to approve names, the Lanternfold setting and which residents come first (suggested: Alder, Hazel, Fen, Juni); a resident definition with attributes, schedule and inference context per character; portraits; spawn and navigation in the glade or a village map; relationships between them; inference-driven thoughts only, no scripted routines. Mirrored right rows are fine.

## Done

- [x] **Dispersed homesteads and sprite chooser (2026-11-28).** Lanternfold is now separate family clearings in the forest, not one village block (see [plan revision](docs/VILLAGE-PLAN.md)). Right-click a village sprite in game to choose between its candidates (art session exports them to `art/village/candidates/`; choice kept in `user://village_art_choices.json`).

- [x] 2026-11-28 Lanternfold and Dewmeadow placeholders: manifest-driven coloured footprints for 127 props (6 homesteads, commons, glade, animal habitats), walkable lanes, brook with bridge, two minimap regions, art swap-in by dropping `art/village/<id>.png`; `village_layout_smoke` checks it.
- [x] 2026-11-27 Project memory system: memory layers map and experiment-entry format in the knowledge README, learn-on-close and negative-results rules in AGENTS.md, preference memory seeded.
- [x] 2026-11-27 Biped walk-sheet route (Klein + 4-walk LoRA) adopted and saved as `tools/biped_sheets/` with a method note; quadruped routes judged not good enough.
- [x] 2026-11-27 Situational awareness redesign: compact `surroundings` summary (density words plus close-by notable things) with registered sources, replacing per-object lists. 4 live cycles with 9 residents applied 35 of 35 asked thoughts.
- [x] 2026-11-27 Reinstated GnomeWorld commits: sprite regeneration, scenery depth, travel pace, camera, drizzle surfaces, tree spacing, scenery audio, tall-grass rustle, Scratchy/Wolfy/Rowan, wanderlust. Skipped: garden soil terrain, rain-fed garden, and every thought-system commit (#229 thoughts-only, prompt, trace and diagnostics).
- [x] 2026-11-27 Repeated thoughts: the brain re-asks up to twice for residents whose reply repeated an earlier thought. The retry hides old thoughts, because the 4B model copies anything it sees. It keeps the first answer if a retry fails. A 12-cycle live Qwen3 4B run applied 70 of 70 asked thoughts. The game also keeps a thought whole when only part of it is new. Sampling variety now actually applies. Apostrophe variants no longer count as new text.
- [x] 2026-11-27 Thoughts sanity check: confirmed model replies are parsed and applied correctly. Added local sampling variety (temperature, penalties, seed) and a grounded `notice_this_time` hint per resident.
- [x] 2026-11-27 Project cleanup: removed the autonomous development loop, GitHub tracking and stale artifacts.
