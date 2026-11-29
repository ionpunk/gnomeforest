# Fast decision model research (#225)

Date 2026-11-28. Desk research only: nothing was downloaded or run, and no tokens/s figure below was measured on Kevin's GTX 1080. Figures marked (est.) are my arithmetic, not benchmarks. Feeds the System 1 item in [PLAN](../PLAN.md) and the #225 line in [TODO](../../TODO.md).

## Current stack (from the repo)

- Thoughts: `qwen3:4b-instruct-2507-q4_K_M` on Ollama, models in `F:\ollama\models`, `/v1/chat/completions` with `response_format: json_object`, one request in flight ([ADR-003](../decisions/ADR-003-local-development-inference.md), README). Six residents in one batch took 5.7 s, which is far too slow for a per-resident action tick.
- GPU: GTX 1080, 8 GB, shared with ComfyUI (SDXL / FLUX Klein 4B GGUF). One GPU workload at a time is the current rule, so a decision model only fits alongside the 4B thought model (about 2.5 to 3 GB) if it stays under about 2 GB.

## What Kevin's two candidates actually are

Both are **classifier-style "decision" models, not chat models**. They take a situation (the "state") and a question with a list of options described in words, run one forward pass over the prompt, and read probabilities for the options from a trained readout on the last token. There is no text generation, so output is never invalid JSON and always one of the offered options. This is the same idea as "score the shortlist by logprobs", with a head trained for it. Both copy the request shape of TypeSafe's commercial "Jev" model.

| | Jeff-Qwen3.5-0.8B | Decider 2B |
|---|---|---|
| Publisher | Mathias Strasser (`mstrasser`); code with Denis Yarats. Independent of Jev and of Qwen. | `Mapika` (also a 4B). Independent. |
| Base | Qwen3.5-0.8B (hybrid gated DeltaNet + attention, 24 layers) | Qwen3.5-2B-Base (1.9B) |
| Version seen | v1.3 (new adapter-based 0.8B base) | v12 |
| Trained for | Zero-shot classification among described options (choice up to 254 options, yes/no, scale). Weak on multi-step reasoning. Own tests: 79.1 (0.8B) and 82.0 (2B) on a five-benchmark panel vs Jev 83.0; a Hacker News user measured about 70% on their own cases. | Typed decisions with calibrated probabilities. Data: CLINC150, sarcasm, NLI, GSM8K etc., generated smart-home requests and state-tracking, document questions; Decision Index 0.3 score 38.17 (author-measured). Yes/no probabilities are no longer calibrated in v12. |
| Licence | Weights Apache-2.0, code MIT. Training data not released, some sources CC BY-SA. | Weights Apache-2.0; some training sources are non-commercial or unlicensed, so check before shipping commercially. |
| GGUF | `mstrasser/jeff-base-gguf` (Q8_0 and Q4_K_M, base plus small LoRA GGUF adapters); single-file BF16 repack `ZephClick/jeff-qwen3.5-0.8b-gguf` is 2.03 GB (third party, wants Zeph's decide engine). Exact Q8_0/Q4_K_M sizes not read (page returned 401); plain Qwen3.5-0.8B is 0.53 GB Q4_K_M and 0.81 GB Q8_0, so expect about that. | `Mapika/decider-2b-GGUF`: Q4_K_M 1.3 GB, Q8_0 2.0 GB (recommended), BF16 3.8 GB. |
| How to run | Native: `jeff-serve` (PyTorch, `/v1/systemone`). Reported latency (200-token prompt, median): 22 ms on RTX PRO 6000, 28 ms on M4 Max, 463 ms on 32 CPU threads. The GGUF route needs a custom readout, not stock `llama-server` text output. | `decider-ai[gguf]` Python package or `decide_gguf.py`; answer = logits of the option-letter tokens divided by a fitted temperature. Stock llama.cpp loads the file but its generated text is not the answer. One prompt per decode is advised (batched prompts shift probabilities). CUDA path tested; CPU and Metal not. |

Sources: [Jeff GitHub (malcolmgreaves/jeff mirror)](https://github.com/malcolmgreaves/jeff), [Jeff write-up](https://www.developersdigest.tech/blog/jeff-jev-compatible-decision-models-2026), [mstrasser/jeff-base-gguf](https://huggingface.co/mstrasser/jeff-base-gguf), [ZephClick repack](https://huggingface.co/ZephClick/jeff-qwen3.5-0.8b-gguf), [Mapika/decider-2b](https://huggingface.co/Mapika/decider-2b), [Mapika/decider-2b-GGUF](https://huggingface.co/Mapika/decider-2b-GGUF). Not to be confused with AWS "Strands Decider 2B", a separate release.

**Fit for GnomeForest.** Strong: validity by construction, one prefill-only pass, calibrated probabilities (we can sample from them for personality variety instead of always taking the argmax), and Jeff can be fine-tuned cheaply (author reports about 30 minutes on 11k examples). Weak: both are zero-shot generalists with no game knowledge, they cannot reason over several needs and traits at once, and quality depends heavily on how each option is worded. The Jeff GGUF path through llama.cpp is unproven for us, and the Qwen3.5 hybrid architecture on Pascal CUDA is unverified.

## Generative alternatives (2026, 0.5 to 3B)

| Model | Params | Quant and file | Est. VRAM (weights + ctx 2k) | Licence | Notes | Source |
|---|---|---|---|---|---|---|
| Qwen3.5-0.8B | 0.8B | Q4_K_M 533 MB, Q8_0 812 MB | about 0.9 to 1.3 GB | Apache-2.0 | Non-thinking by default; same base as Jeff | [unsloth GGUF](https://huggingface.co/unsloth/Qwen3.5-0.8B-GGUF) |
| Qwen3.5-2B | 2B | Q4_K_M 1.28 GB, Q5_K_M 1.44 GB, Q8_0 2.01 GB | about 1.6 to 2.5 GB | Apache-2.0 | Non-thinking by default (no `/no_think`; use `enable_thinking: false`); card warns the 2B can loop in thinking mode | [unsloth GGUF](https://huggingface.co/unsloth/Qwen3.5-2B-GGUF) |
| Qwen3-1.7B | 1.7B | Q4_K_M 1.11 GB, Q8_0 1.83 GB | about 1.4 to 2.2 GB | Apache-2.0 | `/no_think` switch. Best accuracy in a community sub-2B agent test (0.960) but about 10.6 s per task in that test, probably with thinking on | [unsloth GGUF](https://huggingface.co/unsloth/Qwen3-1.7B-GGUF) |
| LFM2.5-1.2B-Instruct | 1.2B | Q4_K_M 731 MB, Q8_0 1.25 GB | about 1.0 to 1.6 GB | LFM Open License v1.0 (read terms) | On-device design; community test: 0.920 agent score at 1.57 s per task, best speed/quality ratio | [LiquidAI GGUF](https://huggingface.co/LiquidAI/LFM2.5-1.2B-Instruct-GGUF) |
| Gemma 4 E2B-it | 2B effective (4.6B stored) | Q4_K_M 3.11 GB | about 3.5 to 4 GB | Apache-2.0 | Native function calling; too big to share the card comfortably | [unsloth GGUF](https://huggingface.co/unsloth/gemma-4-E2B-it-GGUF) |
| FunctionGemma | 270M | small (size not checked) | under 1 GB | Gemma terms | Purpose-built function caller; weakest reasoning | see [tool-calling benchmark](https://github.com/MikeVeerman/tool-calling-benchmark) |
| SmolLM3-3B, Granite 4 micro, Phi | n/a | not evaluated | n/a | n/a | Search returned no 2026 small-model decision benchmarks for these; skipped | |

Benchmark context: [vdf.ai small-model roundup](https://vdf.ai/blog/best-small-language-models/), [promptquorum tool-calling tests](https://www.promptquorum.com/power-local-llm/best-local-models-tool-calling-2026), [MikeVeerman/tool-calling-benchmark](https://github.com/MikeVeerman/tool-calling-benchmark). These are single small community tests, so treat them as hints.

## Expected speed on a GTX 1080

No GTX 1080 benchmark for any of these models exists that I could find. The only Pascal anchor is the llama.cpp CUDA scoreboard ([discussion 15013](https://github.com/ggml-org/llama.cpp/discussions/15013)): a GTX 1080 **Ti** (484 GB/s) runs llama 7B Q4_0 at pp512 about 1084 t/s and tg128 about 62 t/s. The 1080 has 320 GB/s, so scale by about 0.65 (est.): a 7B Q4 at pp about 700 and tg about 40 t/s.

Estimates by size (est., Pascal has no tensor cores, so prefill is compute-bound and decode is bandwidth-bound):

| Model file | Prefill (est.) | Decode (est.) | 200-token decision | 20-token JSON answer |
|---|---|---|---|---|
| 0.8B Q8_0 (0.8 GB) | 4,000 to 6,000 t/s | 120 to 200 t/s | about 40 to 60 ms | about +120 ms |
| 1.2B to 1.7B Q4 (0.7 to 1.1 GB) | 3,000 to 5,000 t/s | 100 to 180 t/s | about 50 to 80 ms | about +150 ms |
| 2B Q4_K_M (1.3 GB) | 2,000 to 3,500 t/s | 80 to 130 t/s | about 70 to 110 ms | about +200 ms |
| 2B Q8_0 (2.0 GB) | 1,800 to 3,000 t/s | 55 to 90 t/s | about 80 to 120 ms | about +300 ms |

Risks: Qwen3.5's gated DeltaNet layers are newer in llama.cpp CUDA and may not be as fast or as well tested on Pascal; the dedicated fused kernels are reported for Apple Silicon and the ik_llama.cpp fork. Qwen3 (plain attention), LFM2.5 and Gemma are safer for speed. A decision model that only prefills (Jeff, Decider) is about 3 to 4 times cheaper per call than one that also generates a JSON answer. Ten to fifteen residents deciding once each per tick would cost roughly 0.6 to 1.5 s of GPU time per tick for a prefill-only 0.8B to 2B model if requested one by one, and less with the tactics below.

## Runtime tactics

1. **Score, do not generate.** Present the shortlist as lettered options, run one prefill, and read the logprobs of the option tokens (llama.cpp `n_probs` / `logprobs` on a 1-token completion). Result is always valid, deterministic cost, and the probabilities allow weighted sampling for personality variety. This is what Jeff and Decider do natively; for a generic instruct model it works zero-shot with the right prompt but is less calibrated.
2. **If generating, constrain it.** llama.cpp supports GBNF grammars and JSON-schema constraints (`response_format` with `json_schema`, or `grammar`); make the schema an `enum` of the offered action IDs so an invalid action is impossible. Keep the output to `{"action":"<id>"}` and put any thought text elsewhere (the 4B model). Ollama's `format` field does the same via llama.cpp.
3. **KV-cache reuse.** Put the static part first (rules, action vocabulary, per-resident traits) and the volatile part last (needs, nearby places, time/weather, shortlist). llama-server's `cache_prompt` and per-slot caches then skip re-evaluating the prefix. One slot per resident (`--parallel N` with a fitted context) keeps each resident's prefix warm.
4. **Batching.** llama-server continuous batching (`--parallel 4` to 8, `--cont-batching`) serves several residents in one pass of the weights. Decode is bandwidth-bound, so batching decode is nearly free; prefill is compute-bound, so batching prefill gains little. For Decider, the card warns that scoring several prompts in one decode shifts probabilities; test it before relying on it. One request holding all residents (the current thought format) is the wrong shape here: it forces long generation.
5. **CPU instead of GPU.** The i7-8700K (6 cores / 12 threads) with 48 GB RAM is a sensible home for a 0.8B decision model: Jeff 0.8B measured 463 ms per decision on 32 server threads, so expect roughly 0.5 to 1 s on 12 threads (est.), too slow for a fast tick across many residents but acceptable at a few decisions per second. The CPU option frees all 8 GB for ComfyUI. Prefer a GPU with 1 to 2 GB of VRAM when the thought model and the decision model are both resident; offload the decision model to CPU only while sprites are being generated.
6. **Residency.** Run a second server on its own port (for example `llama-server` on 11440, model files under `F:\models\decision\`). Never let Ollama or Hugging Face caches default to C:; set `HF_HOME=F:\hf-cache`, `LLAMA_CACHE=F:\llama-cache` and `OLLAMA_MODELS=F:\ollama\models`.
7. **Pascal specifics.** Use GGUF K-quants (Q4_K_M, Q5_K_M, Q8_0); avoid BF16 files on the GPU (no bf16, FP16 is weak, so FP32 or Q8_0 activations are used). Build llama.cpp with CUDA architecture 61 and flash-attention off or on as measured (the 1080 Ti shows only about 5% gain).

## Ranked shortlist to benchmark

Ranked by how likely each is to meet "valid, fast, low invalid rate" on this machine, not by raw quality.

1. **Decider 2B, Q8_0 (2.0 GB), with Q4_K_M (1.3 GB) as the speed variant.** Source: [Mapika/decider-2b-GGUF](https://huggingface.co/Mapika/decider-2b-GGUF). Apache-2.0, loadable by llama.cpp, documented GGUF scoring path (`decide_gguf.py`, `decider-ai[gguf]`), 1.9B base so more capacity for need/trait context than 0.8B. Prefill only; no JSON parsing; calibrated probabilities. Risks: Qwen3.5 on Pascal CUDA, no game training, no published latency.
2. **Jeff-Qwen3.5-0.8B (v1.3 base GGUF, Q8_0 about 0.8 GB, Q4_K_M about 0.5 GB expected).** Source: [mstrasser/jeff-base-gguf](https://huggingface.co/mstrasser/jeff-base-gguf) plus its code at the GitHub project (README linked above; the BF16 repack `ZephClick/jeff-qwen3.5-0.8b-gguf` is 2.03 GB and needs Zeph's engine). Smallest and fastest, and the only one with a cheap documented fine-tune path (about 30 minutes on 11k examples), which could teach it GnomeForest's actions later. Risks: the GGUF needs a custom readout, so first confirm the llama.cpp or `jeff-serve` route runs on a 1080; accuracy about 79 on its own panel.
3. **Qwen3.5-2B Q4_K_M (1.28 GB) as a generic generative baseline.** Source: [unsloth/Qwen3.5-2B-GGUF](https://huggingface.co/unsloth/Qwen3.5-2B-GGUF). Test two modes: grammar-constrained enum JSON, and one-token logprob scoring. This shows whether a trained decision head beats a plain instruct model, and it works with the stock Ollama or llama-server we already know. Thinking off.
4. **LFM2.5-1.2B-Instruct Q4_K_M (731 MB).** Source: [LiquidAI/LFM2.5-1.2B-Instruct-GGUF](https://huggingface.co/LiquidAI/LFM2.5-1.2B-Instruct-GGUF). Smallest generative option, best speed-to-quality ratio in the community test, non-Qwen architecture (safe Pascal path). Check the LFM licence before shipping.

Control: the current Qwen3-4B-Instruct-2507 Q4_K_M, run the same way, as the quality ceiling and latency floor.

## Proposed benchmark method

1. **Fixture set.** Capture 200 to 300 real decision prompts from the game: each has needs, Big Five x/5, inventory, nearby places, time/weather, and a shortlist of 5 to 30 valid action IDs. Cover hungry, tired, resting and busy residents, mid-goal steps, world changes, and failure cases (target gone, inventory full). Keep them as JSON under `tests/fixtures/` with a rubric: the set of acceptable actions per prompt, written by hand for a 50-prompt gold subset (Kevin or I draft; Kevin's call on disputed ones). Shortlist sizes should vary: 5, 10, 20, 30.
2. **Install.** Ask Kevin before downloading anything. Put files in `F:\models\decision\<name>\` with `HF_HOME` and `LLAMA_CACHE` on F:. Use a current CUDA llama.cpp build (arch 61) and run `llama-bench` on each file first for pp and tg numbers on the 1080.
3. **Metrics per model and mode.** (a) Invalid-proposal rate (output not in the shortlist or unparseable) over all fixtures; (b) agreement with the gold subset and with the 4B control; (c) latency p50 and p95 for a single decision and for 12 residents sequentially, in parallel slots (4 and 8), with the thought model loaded and with it idle; (d) VRAM peak (`nvidia-smi`); (e) variety: entropy of choices across residents with different Big Five profiles, and repeat rate for the same resident across 10 ticks (the 4B was reported to repeat itself); (f) sensitivity: reorder the shortlist and reword option text, measure choice flips; (g) CPU-only latency with 6 and 12 threads.
4. **Pass bar.** Invalid rate 0% by construction for scored or grammar modes, otherwise under 1%; p95 under 300 ms single, 12 residents under 1.5 s; VRAM under 2 GB beside the 4B; gold agreement within 10 points of the 4B control.
5. **Order.** llama-bench all four, then Decider and Jeff scoring runs (confirm the readout works on this build), then Qwen3.5-2B and LFM2.5 in both constrained-generation and logprob modes, then the 4B control. Record results here with a recommendation (replace, complement or skip) and note any rejected model with the reason and what would justify a retry, per the knowledge README format.

## Open questions

- Does the Jeff GGUF readout run in stock llama.cpp, or only through `jeff-serve` or the Zeph engine? If PyTorch only, `jeff-serve` on Pascal is "much slower" without its CUDA kernels per the README.
- Do Qwen3.5 hybrid layers run at full speed on compute 6.1 in current llama.cpp CUDA?
- Whether the GPU can host the 4B thought model and a 1 to 2 GB decision model at once while ComfyUI is idle (sprite generation still needs exclusive use).

## Downloaded (2026-11-28)

All in `F:\GnomeWorld\models\decision\`, one folder per source repo, sha256 checked against the Hugging Face LFS ids:
- `Mapika_decider-2b-GGUF/`: `decider-2b-v12-Q4_K_M.gguf` (1.27 GB), `decider-2b-v12-Q8_0.gguf` (2.01 GB), `decide_gguf.py`, `decider_config.json`.
- `mstrasser_jeff-base/`: v1.3 safetensors (1.71 GB) with `readout.safetensors` and `decision_config.json`, for the native PyTorch path or a local GGUF conversion.
- `ZephClick_jeff/`: `jeff-0.8b-bf16.gguf` (2.03 GB, older Jeff with the readout baked into the output head). Pascal has no fast BF16, so requantize locally before benchmarking.
- `unsloth_Qwen3.5-2B-GGUF/`: `Qwen3.5-2B-Q4_K_M.gguf` (1.28 GB).
- `LiquidAI_LFM2.5-1.2B-Instruct-GGUF/`: `LFM2.5-1.2B-Instruct-Q4_K_M.gguf` (0.73 GB) and its licence.

Gotcha: `mstrasser/jeff-base-gguf` answers 401 (private), so the research note's first Jeff link cannot be downloaded.


## Benchmark harness

Built 2026-11-28 while the GPU was busy with sprite generation, so **nothing below has been run against a model**; only `--dry-run` and `--self-test` were executed. Files:

- `tools/decision_bench/capture_prompts.gd`: headless Godot capture, no inference. Opens a scratch world, sets up scenarios (resident, hour, weather, hunger, place, busy or resting, world changes) and records each decision as a JSONL line.
- `tools/decision_bench/gold_scenarios.json`: 42 gold scenarios (data), each with `expected` (several acceptable option ids) and a one-line `rationale`. **Draft gold for Kevin to review.** They are judgment calls, not ground truth.
- `tools/decision_bench/run_bench.py`: the runner (standard library plus `requests`).
- Output, git-ignored: `.development/decision-bench/prompts.jsonl`, `game_system.txt`, `meta.json`, and `results/<run-name>.jsonl` plus `.summary.json`.

### What the prompts are

262 prompts by default: 42 gold, 189 random action prompts, 31 random goal-ledger prompts (seed 225, byte-identical on a rerun). Each has a natural-language `state`, a `question`, and 3 to 30 `options` (median 9). Options are the actions the world really offers (the same `_can_do`, schedule and route filter `perception()` uses) plus decoys the world would reject, shuffled. Every option carries `valid` and, when false, the reason, so "chose a world-invalid option" is measurable. About half of all options are valid; no prompt lacks a valid option. Coverage: nine residents including the nocturnal owl and the pond fish, 22 distinct hours, clear, mist and drizzle, idle, busy and resting residents, hunger 8 to 95, unread note, empty berry patch, ripe carrots, visitor acorn, tree rustle, bonded neighbour, carried items, last-action failure. The ledger prompts use the goal-ledger shortlist (the ledger is not wired into the game; the context is built as in [goal-ledger](goal-ledger.md), and there are only six goals, so those lists are 3 to 6 long). `game_user` holds the exact user message `GladeBrain._prompt_context` would send for that resident, with the offered list replaced by the benchmark options, for the Qwen3 4B baseline.

Recapture (CPU only, a few seconds, no model):

```
godot --headless --path . --script res://tools/decision_bench/capture_prompts.gd -- --count=220 --seed=225
```

`--out=DIR` changes the folder; `--print-valid` prints each prompt's valid ids (useful when editing gold). After editing the gold file, recapture; the runner's `--dry-run` fails if a gold option is not world-valid.

### Backends

| Backend | Request | Use for |
|---|---|---|
| `llama_logprob_decider` | `llama-server` `/completion`, lettered options, 1 token, `n_probs`, readout over the offered letters at T 2.465 | Decider GGUF scored through stock llama.cpp |
| `llama_logprob_jeff` | same readout, "live-last" layout (instructions and options first, state last), T 1.012, offered codes logit-biased into the top-N | Zeph Jeff GGUF (readout is the output head) |
| `llama_logprob_chat` | same readout with a chat template (`chatml_nothink`, or `--template lfm`), T 1 | Generic instruct models (Qwen3.5-2B, LFM2.5) |
| `llama_json_enum` | `/v1/chat/completions`, `response_format` JSON schema with an `enum` of the offered ids | Constrained generation |
| `llama_gbnf` | `/completion` with a GBNF grammar that only allows the offered ids | Constrained generation, no schema support needed |
| `decide_gguf` | Decider's own `decide_gguf.py` in this process (llama-cpp-python) | The exact Decider readout |
| `qwen3_baseline` | The game's own request (system prompt, JSON context, `json_object`, game sampling) to Ollama's `qwen3:4b-instruct-2507-q4_K_M`, parsing `action` | Control: quality ceiling, latency floor, real invalid rate |

The two `llama_logprob_decider` and `_jeff` prompts are **approximations** of the real prompt builders (`decider.prompt`, the `jeff` package, neither installed). They test whether a stock llama.cpp readout is good enough; `decide_gguf` is the faithful Decider number. There is no faithful Jeff path yet: the Zeph GGUF is meant for Zeph's own engine, and `mstrasser_jeff-base` needs the `jeff` package and PyTorch (not installed).

Metrics (summary JSON): latency p50, p95 and mean (ms, requests that succeeded, first 2 excluded as warm-up); `invalid_proposal_rate` (answered with a world-invalid or unknown id; `no_answer_rate` and `invalid_rate_over_all_prompts` count unparseable answers too); `gold_agreement` over the gold prompts; option-distribution entropy three ways (`mean_normalized_prob_entropy` of each prompt's probabilities, `chosen_id_entropy_bits` and `chosen_position_entropy_bits` across prompts, the last for position bias); `agreement_with_control` when `--control` points at the baseline results; `readout_coverage_mean` (share of offered codes the server returned logprobs for, should be 1.0); `--reorder-check N` flips (choice changes when the option order is reversed); `--vram` samples `nvidia-smi` (peak minus the starting figure, whole GPU).

### Checks that need no model

```
python -I tools/decision_bench/run_bench.py --self-test     # parsers and scoring on canned server responses
python -I tools/decision_bench/run_bench.py --dry-run       # validates every prompt, builds every backend's request, reports environment
python -I tools/decision_bench/run_bench.py --dry-run --backend decide_gguf --gold-only
```

The 2026-11-28 dry run formatted 262/262 requests for all seven backends. Estimated prompt size (chars / 3.6): 410 tokens median and 690 max for the lettered prompts, 1,700 median and 2,150 max for the baseline's game JSON. It reported missing: `llama-server` and `llama-quantize` (not on PATH, no llama.cpp build installed), and the Python packages `llama_cpp`, `transformers`, `decider` and `torch`. `requests` and `numpy` are present, Ollama is installed.

### Running it, in order

Do not start any of this while sprite generation owns the GPU (check `nvidia-smi`: it showed 6.7 GB and 100% while the harness was written). The runner refuses to start when the GPU has more than 1500 MiB in use (a `llama-server` you started yourself counts, so pass `--max-gpu-used-mib 4000` once your server is up, or `--force`). Keep every cache on F: (`HF_HOME=F:\hf-cache`, `LLAMA_CACHE=F:\llama-cache`, `OLLAMA_MODELS=F:\ollama\models`). Models stay in `F:\GnomeWorld\models\decision\`; the runner reads them from there.

0. Prerequisite (needs Kevin's go-ahead, it is a download): a CUDA llama.cpp build for compute 6.1, for example `cmake -B build -DGGML_CUDA=ON -DCMAKE_CUDA_ARCHITECTURES=61`, giving `llama-server` and `llama-quantize`. Capture once: the command above.
1. **Control, Qwen3 4B** (Ollama, already installed): `ollama serve`, then
   `python tools/decision_bench/run_bench.py --backend qwen3_baseline --model qwen3:4b-instruct-2507-q4_K_M --run-name qwen3-4b --vram --max-gpu-used-mib 8000`.
   Its `results/qwen3-4b.jsonl` is the `--control` file for every later run. Expect about 1 to 2 s per decision, since it also writes a thought.
2. **Decider 2B Q8_0, llama-server readout.** Start `llama-server -m F:\GnomeWorld\models\decision\Mapika_decider-2b-GGUF\decider-2b-v12-Q8_0.gguf --port 11440 -c 4096 -ngl 99 -np 1`, then
   `python tools/decision_bench/run_bench.py --backend llama_logprob_decider --run-name decider-q8 --control .development/decision-bench/results/qwen3-4b.jsonl --vram --max-gpu-used-mib 8000 --reorder-check 40`.
   First check `readout_coverage_mean` is 1.0 and that Qwen3.5 hybrid layers run at a sane speed on Pascal; if not, stop and record it.
3. **Decider exact readout** (needs `pip install decider-ai==1.5.0 llama-cpp-python transformers` with a CUDA build, a download decision): `python tools/decision_bench/run_bench.py --backend decide_gguf --gguf F:\GnomeWorld\models\decision\Mapika_decider-2b-GGUF\decider-2b-v12-Q8_0.gguf --run-name decider-q8-exact --control ...`. `--n-gpu-layers 0` runs it on the CPU (then the GPU check is skipped). Compare with step 2: if the stock readout agrees, the plain server is enough. Then repeat step 2 with the `Q4_K_M` file (`--run-name decider-q4`).
4. **Jeff 0.8B.** The Zeph GGUF is BF16, and Pascal has no BF16 math, so requantize first:
   `llama-quantize F:\GnomeWorld\models\decision\ZephClick_jeff\jeff-0.8b-bf16.gguf F:\GnomeWorld\models\decision\ZephClick_jeff\jeff-0.8b-q8_0.gguf Q8_0`
   (a newer llama.cpp may want `--allow-requantize` for a BF16 source; add `--output-tensor-type f16` if the readout head looks noisy, the head is mostly zero rows). Serve it the same way on port 11440 and run `--backend llama_logprob_jeff --run-name jeff-q8`. The head scores only the answer codes, every other token has logit 0, so the runner biases the offered codes into the top-N; if `readout_coverage_mean` is below 1.0 the readout is not reaching the server's output and the result is meaningless. This path is unproven. The native route (`mstrasser_jeff-base` plus the `jeff` package, PyTorch, no CUDA kernels on Pascal) is not wired into the runner.
5. **Generic instruct, scored and constrained.** For `F:\...\unsloth_Qwen3.5-2B-GGUF\Qwen3.5-2B-Q4_K_M.gguf` run `--backend llama_logprob_chat`, `llama_json_enum` and `llama_gbnf` (one server start, three runs; add `--jinja` to `llama-server` for the JSON-schema chat route). Repeat for `LFM2.5-1.2B-Instruct-Q4_K_M.gguf` with `--template lfm` for the logprob and GBNF runs.
6. Fill a results table here: p50 and p95 latency, invalid rate, gold agreement, agreement with the 4B, entropy, VRAM, per model and mode. The pass bar is the one under "Proposed benchmark method". Still to measure by hand with `llama-bench`: tokens per second, and the 12-resident and parallel-slot latencies, which this runner does not do.

Notes and limits. `--cache-prompt` is off so latency includes prefill; turn it on to see the prefix-cache gain. Gold agreement over 42 prompts is coarse (one prompt is 2.4 points); read it next to the invalid rate. Option order is shuffled and fixed per prompt, so position bias shows up in `chosen_position_entropy_bits`. Busy and resting prompts are included although the game only asks ready residents; they test decisions under interruption. The game's own sampler settings are used for the baseline only; the other backends are greedy. The state text carries no `recent_thoughts`, so the repetition problem of the 4B is not covered by this set.
