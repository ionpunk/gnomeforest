# Large parallel prompt on a light model (Haiku)

2026-11-29. One trial: the full 19-resident context (`world.perception`, batch limit lifted, about 56,900 characters of JSON plus the 3,900-character system text) was given to a Haiku subagent, which wrote the reply JSON.

- Result: valid JSON, all 19 residents answered, every action id was offered to that resident, no empty thoughts (`tools/decision_bench/check_reply.py`). It took about 39 seconds including file reads.
- Thoughts were grounded in the supplied facts (clover patches, insects over the marsh).
- Limits of the trial: a single sample, no repeated-thought check and no judgement of voice quality. A local 4B model is a different matter; the 10-per-request cap and the one-at-a-time default exist for it.
- Reproduce: dump the prompt with a short SceneTree script (`world.inference_batch_limit = 99`, `world.perception(false, true)`), give both files to a model, score with `check_reply.py`.
- Retry the comparison once the prose narrator exists: same scenarios, JSON against prose, on prompt size and invalid-proposal rate.
