# Prompt forms and speed on the game's local model

2026-11-29. Model: `qwen3:4b-instruct-2507-q4_K_M` through Ollama on the GTX 1080 (store `F:\ollama\models`; start with `OLLAMA_MODELS=F:\ollama\models ollama serve`). One resident per request, the game's own request shape (160 tokens). 36 requests per form across 18 residents and two hours of the day; scratch dump script and runner: `tools/decision_bench/compare_forms.py`.

| | structured JSON | prose |
|---|---|---|
| median latency | 1.80 s | 1.83 s |
| prompt tokens | 1573 | 1501 |
| reply tokens | 55 | 58 |
| valid JSON | 36/36 | 36/36 |
| action offered (or null) | 35/36 | 35/36 |
| thought present | 35/36 | 36/36 |

Findings:
- **Prose is no faster for a single resident.** It trims only about 70 of 1,570 tokens, because the 3,900-character system prompt (about 830 tokens) dominates a one-resident request. Its 34% saving applies to the per-resident context, which matters for batches, not for one at a time. Quality was the same on this sample (one sample, 36 requests, same model).
- **Where the time goes** (Ollama's own counters, 12 requests): about 0.7 s to read the prompt and about 1.0 s to write about 55 reply tokens at 54 tokens/s.
- **Ollama already reuses the system prompt.** The identical system text evaluates in about 0.03 s on repeat; only the resident's roughly 650 tokens are read each time. Putting stable text first is already how the request is built.
- **The reply length is the biggest lever:** about 1 s of the 1.8 s is the thought text. A shorter thought limit would be a design choice (Kevin 2026-11-29: the prompt now allows up to 140 characters, and the reply budget is 100 tokens per resident).
- **Next lever to test: concurrent requests.** Decode is memory-bound, so Ollama running two to four requests at once (`OLLAMA_NUM_PARALLEL`) should raise throughput; the game's brain currently allows one request in flight.

## Concurrent requests (measured the same day)

Qwen3 4B, 15 one-resident requests, Ollama started with `OLLAMA_NUM_PARALLEL=4` and `OLLAMA_FLASH_ATTENTION=1`:

| requests at once | time per resident | reply tokens/s |
|---|---|---|
| 1 | 1.87 s | 29 |
| 2 | 1.44 s | 40 |
| 4 | 1.03 s | 51 |

Four at once is about 45% faster per resident, and VRAM rose from about 3.9 GB to 5.6 GB (four context slots). The server must be started with `OLLAMA_NUM_PARALLEL` set (the game cannot set it).

### How to use it (Settings > Requests at once)

1. Start Ollama with `OLLAMA_NUM_PARALLEL=4` (and `OLLAMA_FLASH_ATTENTION=1`), using the same number you pick in the game.
2. In Settings choose "One at a time" and set "Requests at once" (1 to 4; 1 is the default and sends strictly one request at a time). The box is disabled for "All together".
3. Each timer tick the game starts up to that many one-resident requests, then starts the next as each reply arrives. A resident with a request in flight is not asked again. Replies are applied to their own resident in any order, and one failing request does not cancel the others. Asking for more than the server allows just queues the extra requests on the server, with no gain.

Design: `GladeBrain` keeps its single-request machinery and owns up to three helper `GladeBrain` nodes (`workers`, from `idle_worker()`), each with its own request state, retry and fallback chain. Glade keeps each request's resident context beside the request (`thought_requests` for the main brain, `_worker_requests` for helpers). The trace file holds whichever reply was written last.

## Wider repeat (72 residents per form, same day)

Qwen3 4B, 72 one-resident requests per form (18 residents at four times of day), same settings: structured median 1.84 s, valid JSON 71/72, action offered 71/72, thought present 71/72; prose median 1.90 s, valid JSON 72/72, action offered 71/72, thought present 72/72. The two forms are indistinguishable for one-at-a-time requests, so prose stays an opt-in setting (its saving is in batches, where each resident's context is repeated). Ollama's flash-attention setting made no difference to a single stream (1.80 s to 1.87 s).

## Open goal and current action (2026-11-29)

Both prompt forms now state the resident's open ledger goal and current action. Structured form: `world_context.open_goal` (`label`, `step`, `of`, `doing`, or only `label: "no open goal"`) and `world_context.current_action`. Prose form: "Open goal: <label>, step n of m (<step>)." or "No open goal.", then "Current action: <label>." Not yet measured against thought quality with the local model; see `tests/environment_context_smoke.gd` for the shape.
