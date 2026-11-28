# TODO

Bug reports and game changes, recorded as they arrive. Newest first. Move finished items to Done with a one-line outcome. The items below were imported once on 2026-11-27 from the retired GitHub issues (numbers in parentheses, for reference only).

## Open

- [ ] **Smoke tests already failing on GnomeWorld's latest code, and here:** `expanded_pond`, `fernlight_grove`, `moss_sprite`, `root_nook`, `shadow` (headline: new residents and shared timing), plus `tall_grass`, `conversation_topic_ui`. Failing here and before our merges: `mailbox_suggestion`, `movable_world_items`, `resident_inventory`, `resident_schedule`, `resident_suggestion`, `resident_trace_ledger`, `ridge_cairn_clue`, `shared_path_completion_memory`, `weather_memories`. Triage and fix or retire.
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
- [ ] **Local animation experiments: optimize routes A and D, then try quadrupeds.** Scratch work in `.development/anim-experiments/`. Route A = SDXL + Pixel Art XL + OpenPose ControlNet (whole 3×4 walk sheet at 768×1024, cells 256 px → 32 px). Route D = FLUX.2 Klein base 4B GGUF + `svntax-dev` 4-direction walk LoRA (512×512 sheet → 32 px cells). Routes B (Wan 2.2 5B) and C (Hotshot-XL) were tested and dropped: no usable walk. Target is the game's 96×128 sheet (rows down/left/right/up, three columns). Try several gnome designs, then cats/foxes/wolves. Models are on F: under the portable ComfyUI. Status 2026-11-27: route D (Klein + LoRA) is the best; gnomes at LoRA 1.0, quadrupeds at LoRA 0.4 with a negative prompt (see [log](docs/knowledge/animation-experiments.md)). Sheets exist for four gnome designs, fox, cat, wolf, hedgehog, rabbit, frog and owl; review `.development/anim-experiments/report/best_board.png` and `report/index.html`. Decisions needed: mirrored right-facing rows, palette and contrast gap versus the hand-drawn residents, which sheets to adopt. Nothing ships until Kevin picks a route and approves art.
- [ ] **Rebuild the garden clearing beside Himp's hut** (#219; replaces GnomeWorld's walkable soil terrain #195, which we dropped). Also redo the rain-fed garden moisture and radish work (GnomeWorld commit `eda928b`), which depended on that terrain. Move the garden to the left of the hut, using self-contained 32×32 garden-plot tiles. Remove the tree left of the hut and any plants in the footprint. Repair the paths right of the hut so they connect. Keep crop lifecycle, collision, navigation and saves working. Record any placeholder art and its intended reskin.
- [ ] **Reskin Himp's hut** (#220). Static 32 px pixel-art sprite via spritegen. Keep footprint, collision, depth sorting, entry points and lighting. Do after or together with the garden rebuild.
- [ ] **Reskin the logs pile** (#221). Original natural-looking logs sprite. Keep placement, footprint, collision and sorting.
- [ ] **Connect the upper river through the pond and reskin its shoreline** (#137). A continuous watercourse from the upper edge (wider, faster rapids) into the pond, leaving as a calm one-tile channel to the map edge. New pond art with soft grass-to-shore blending. Keep the water mask, fish habitat, minimap and saves working.
  - **Needs your decision (#218):** four spritegen batches produced scenes or islands, not a pond that fits the mask. Choose one path: (1) supply an isolated pond illustration; (2) allow removal-only edits to generated pixels; (3) approve a procedural or hand-authored shoreline.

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

## Done

- [x] 2026-11-27 Situational awareness redesign: compact `surroundings` summary (density words plus close-by notable things) with registered sources, replacing per-object lists. 4 live cycles with 9 residents applied 35 of 35 asked thoughts.
- [x] 2026-11-27 Reinstated GnomeWorld commits: sprite regeneration, scenery depth, travel pace, camera, drizzle surfaces, tree spacing, scenery audio, tall-grass rustle, Scratchy/Wolfy/Rowan, wanderlust. Skipped: garden soil terrain, rain-fed garden, and every thought-system commit (#229 thoughts-only, prompt, trace and diagnostics).
- [x] 2026-11-27 Repeated thoughts: the brain re-asks up to twice for residents whose reply repeated an earlier thought. The retry hides old thoughts, because the 4B model copies anything it sees. It keeps the first answer if a retry fails. A 12-cycle live Qwen3 4B run applied 70 of 70 asked thoughts. The game also keeps a thought whole when only part of it is new. Sampling variety now actually applies. Apostrophe variants no longer count as new text.
- [x] 2026-11-27 Thoughts sanity check: confirmed model replies are parsed and applied correctly. Added local sampling variety (temperature, penalties, seed) and a grounded `notice_this_time` hint per resident.
- [x] 2026-11-27 Project cleanup: removed the autonomous development loop, GitHub tracking and stale artifacts.
