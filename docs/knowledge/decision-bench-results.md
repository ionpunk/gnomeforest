# #225 decision-model benchmark: first run (2026-11-29)

GTX 1080, llama.cpp b12849 (CUDA 12.4 build, extracted in `F:\GnomeWorld\llama.cpp\bin`), models in `F:\GnomeWorld\models\decision\`, 258 captured prompts (`tools/decision_bench/capture_prompts.gd`, villager cast, about half of each option list is a decoy the world would reject), runner `tools/decision_bench/run_bench.py`. Results live in `.development/decision-bench/results/` (git-ignored).

| run | readout | p50 latency | p95 | invalid proposals | agreement with draft gold (38) |
|---|---|---|---|---|---|
| Qwen3 4B Instruct (current game model, Ollama, full JSON reply with thought) | generated JSON | 1,943 ms | 2,358 ms | 13.2% | 36.8% |
| Decider 2B Q8_0 | one-token logprob over lettered options | 164 ms | 242 ms | 19.8% | 44.7% |
| Decider 2B Q4_K_M | same | 190 ms | 274 ms | 19.4% | 52.6% |
| Decider 2B Q8_0, **exact** prompt and calibration (Decider's own code, logits from llama-server) | same readout | 164 ms | 246 ms | 20.2% | 47.4% |
| Qwen3.5-2B Q4_K_M (chatml, no thinking) | same, generic instruct | 220 ms | 311 ms | 20.5% | 31.6% |
| LFM2.5-1.2B Q4_K_M | same, generic instruct | 120 ms | 172 ms | 33.7% | 28.9% |

How to read it:
- **Speed:** the scoring models are about 10 times faster than the current model, because they read the prompt once and pick an option instead of writing a JSON reply. The current model's cost is mostly the reply.
- **Quality is not settled.** The gold set is a draft written for Kevin's review (38 cases, so one case is 2.6 points), and the Decider and Jeff prompts are the runner's approximations of the real prompt builders, not the exact ones. "Invalid proposals" count picks that are decoys; in the game the offered list is already filtered by the world, so real invalid rates should be lower for all models.
- **Decider 2B (Q4_K_M or Q8_0) is the only small model that matches or beats the current model on the draft gold at a tenth of the time.** Generic small instruct models (Qwen3.5-2B, LFM2.5-1.2B) are faster but pick worse.
- **A chooser does not write the thought.** A System-1 model picks the action; the resident's thought text would still come from a language model (or be shown only when asked). That split is the design question behind the System 1 item.

Not run yet: Jeff 0.8B (needs its own server code), Decider through its own `decide_gguf` code (python modules `decider` and `torch` are missing), and JSON-enum or grammar-constrained generation on the current Qwen3 4B.

To repeat: start `llama-server` on port 11440 with a model, then `python tools/decision_bench/run_bench.py --backend llama_logprob_decider --server http://127.0.0.1:11440 --run-name NAME --max-gpu-used-mib 9000` (add `--template chatml_nothink` or `lfm` and `--backend llama_logprob_chat` for generic instruct models). `.development/run_models.ps1` ran the last three.

## Reading the table correctly (Kevin, 2026-11-29)

The two kinds of model do different jobs and should not be ranked against each other. **Qwen3 4B writes the thoughts** (prose that gives the grove depth); a **Decider-style model decides goals and actions**. Qwen3 4B appears in the table only because today it does both in one request, so its row shows what the deciding costs now. The fair comparisons are: the deciders against each other (Decider 2B Q4 and Q8, Qwen3.5-2B, LFM2.5-1.2B), and, separately, the thought writer on thought quality and speed once it no longer has to choose.

Constrained decisions on the same Qwen3 4B (grammar or JSON-schema limited to the offered ids, short prompt, reply is only the action): p50 568 ms, 26% invalid on the decoy-filled lists, 39% gold agreement; both constraint styles gave identical picks. It is faster than the free reply (1,943 ms) but 3 times slower than Decider and no better at choosing, so a general model forced to pick is not a substitute for a trained chooser.

## Exact Decider readout (same day)

Decider's own prompt builder and temperature calibration, with the logits taken from a CUDA `llama-server` (`tools/decision_bench/decider_server.py`, `run_bench.py --decide-server`), matched the runner's approximate prompt: invalid 20.2% against 19.8%, gold agreement 47.4% against 44.7%, p50 164 ms in both. The approximation was close enough for these comparisons. The in-process route (`llama-cpp-python`) does not work on the i7-8700K: the CPU wheels crash with an illegal instruction when the Qwen3.5-based model builds its context (0.3.38 even at backend init; 0.3.30 loads but crashes at context creation). Decider's tokenizer files were copied from the Jeff folder (same Qwen3.5 tokenizer) into the Decider model folder because the GGUF repo ships none.

Jeff's exact readout still needs its own package (`jeff-serve`); the approximate Jeff-style prompt is available as `llama_logprob_jeff` but was not run because Jeff's GGUF is a third-party BF16 repack that expects Zeph's decide engine.


## In-game chooser

2026-11-29, live check of the game's own path (`GladeChooser` in Godot, real `HTTPRequest`) against `tools/start_chooser.ps1` (Decider 2B Q4_K_M, llama-server b12849, `-ngl 99 -c 4096 --parallel 1 --cache-ram 512`), GTX 1080 otherwise idle (498 MiB used before, 1,970 MiB with the server loaded, so about 1.5 GB). A fresh world, every resident asked three times in turn (52 decisions, argmax), prompts of 6 to 14 options and about 530 to 560 tokens, each pick applied through `world.apply_choice`:

| | latency (Godot request to reply) |
|---|---|
| first request (cold) | 404 ms |
| warm p50 | 257 ms |
| warm p95 | 277 ms |
| warm max | 289 ms |

- 0 transport or parse failures; 51 of 52 picks were accepted by the world, and one ledger goal (`pip.graze_the_clover`, picked again right after it ran) was refused by the ledger and recorded, as designed.
- The server's own prompt evaluation is about 210 ms for 530 tokens (2,500 tokens/s); the rest is HTTP and Godot frame timing. Latency grows with the option count (animals with 3 to 8 options about 180 ms, villagers with 12 to 14 about 265 ms).
- **The prompt cache does not help this model.** Every request re-evaluated the whole prompt even when the same resident was asked again: Decider 2B is Qwen3.5-based, whose recurrent layers cannot resume from a shared prefix, and each `--cache-ram` entry is 43 to 64 MiB, so 512 MiB holds only about ten prompts. `cache_prompt` stays on (harmless); do not expect a gain from reordering the prompt.
- With argmax most villagers converged on `core.wander_the_fern` or `fern` by the third pass; the game's default sampling (`chooser_sampling` 1) draws from the calibrated probabilities instead.

## Reviewed gold, 2026-11-30

61 gold scenarios (Kevin reviewed g01 to g13 and accepted the rest; 20 new personal and habitat goal scenarios), prompts re-captured with the world's own goal context (281 prompts). Gold-only runs, 59 scored after 2 warm-up requests, GTX 1080 free of other work:

| Backend | Gold agreement | Invalid picks | Latency p50 | p95 |
|---|---|---|---|---|
| Decider 2B Q4_K_M (`llama_logprob_decider`, the in-game chooser) | 52.5 % | 6.8 % | 212 ms | 262 ms |
| Qwen3 4B Instruct 2507 (`qwen3_baseline`, the game's own request) | 50.8 % | 8.6 % | 1,752 ms | 2,482 ms |

**Recommendation (#225): complement.** Decider 2B chooses (as agreed: same or better agreement, fewer invalid picks, about 8x faster), Qwen3 4B writes the thoughts. This is the setup already in game; keep the 3 s chooser interval. The invalid picks are rejected by the world's validation as before. Raw results: `.development/decision-bench/results/decider-q4-gold-2026-11-30.*`, `qwen3-gold-2026-11-30.*`.

