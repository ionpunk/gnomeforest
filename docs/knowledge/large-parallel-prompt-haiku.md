# Large parallel prompt on a light model (Haiku)

2026-11-29. One trial: the full 19-resident context (`world.perception`, batch limit lifted, about 56,900 characters of JSON plus the 3,900-character system text) was given to a Haiku subagent, which wrote the reply JSON.

- Result: valid JSON, all 19 residents answered, every action id was offered to that resident, no empty thoughts (`tools/decision_bench/check_reply.py`). It took about 39 seconds including file reads.
- Thoughts were grounded in the supplied facts (clover patches, insects over the marsh).
- Limits of the trial: a single sample, no repeated-thought check and no judgement of voice quality. A local 4B model is a different matter; the 10-per-request cap and the one-at-a-time default exist for it.
- Reproduce: dump the prompt with a short SceneTree script (`world.inference_batch_limit = 99`, `world.perception(false, true)`), give both files to a model, score with `check_reply.py`.
- Retry the comparison once the prose narrator exists: same scenarios, JSON against prose, on prompt size and invalid-proposal rate.

## Prose narrator trial (same day)

`tools/decision_bench/narrator.py` rewrites each resident's context as a short English "situation" paragraph (identity, voice, temperament, time and weather, pressing needs, close-by places, neighbours and what they are doing, relationships, memories) and keeps `offered_actions` and goal ids exact beside it.

- Size: 61,742 characters of JSON became 21,094 (34%).
- Haiku, same system text, same scenario: valid JSON, all 19 answered, 18 usable. One reply (Wolfy) named a goal id that was not in his list (`core.forage_berries`), which the world's validation would reject. The JSON form scored 19 of 19 on the single earlier trial. Time 21 s against 39 s.
- Thoughts were in voice and on the supplied facts. The prototype drops fields the JSON form carries (action targets, `mine_work` details, inventory, movable items), so those scenarios are not tested yet.
- Next: port the best variant to GDScript, widen the facts it keeps, and run several samples per form (and a local model) before making it the default. One sample each is not enough to claim either form is better.

## Shipped as an option

`ContextNarrator` (GDScript) builds the prose from the same character canon and `world_context` the structured prompt uses, so it keeps whatever that context holds (inventory, movable items, clues, memories). Settings: "How residents are described" (`prompt_form` 0 structured, 1 prose). Structured stays the default until a wider comparison on a local model supports changing it. The extras that need exact values (notice, visitor note, wanderlust, seed sorting, mine work, shared path stone) are still passed as structured fields beside the prose.
