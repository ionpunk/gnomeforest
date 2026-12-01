# System 1 chooser (Decider 2B in game)

2026-11-29, first version, for the demo. Decider 2B (Q4_K_M GGUF) on llama.cpp's `llama-server` picks each waiting resident's next action or goal; Qwen3 4B (the existing `GladeBrain`, Ollama) writes only the thought. Code: [scripts/chooser.gd](../../scripts/chooser.gd) (`GladeChooser`), the chooser section of [world.gd](../../scripts/world.gd) (`chooser_options`, `apply_choice`, `apply_chosen_thoughts`, check-ins), the chooser section of [glade.gd](../../scripts/glade.gd). Tests: `tests/chooser_smoke.gd`, `tests/chooser_integration_smoke.gd`. Benchmark background: [decision-bench-results.md](decision-bench-results.md).

## How a decision runs

1. **Tick.** `chooser_timer` fires every `chooser_interval` real seconds (default 3 s, Settings "Time between choices"). Each tick asks about at most one resident, and only when no chooser request is in flight and the server is not backing off after a failure.
2. **Who.** `world.perception(false, true, {}, 1)`: the same rotation as model requests (`_inference_batch_ids`), so it first runs `_continue_active_goals()` and skips residents mid-goal, residents with a thought request in flight, and residents already queued for the chooser. Only `ready_for_decision` residents are asked.
3. **Options.** `world.chooser_options(actor, entry)`: "Continue: <goal>, step n of m" first (only at a check-in, below), then the entry's `offered_actions` (already filtered by `_can_do` and `_has_action_route`, labels and targets from `ACTIONS`, Ripple's pond routines), then the entry's `goal_ledger` shortlist (max 8, label plus description). Nothing outside those lists is offered.
4. **Prompt.** `GladeChooser.state_paragraph(entry)` (the benchmark's `_state_text`, character lines first) plus `build_prompt()`: exactly `run_bench.build_lettered_prompt` with `layout=state_first`, `template=none` (A..Z, then AA, AB...). `POST /completion` with `n_predict 1`, `n_probs max(64, n+16)`, `temperature 0`, `cache_prompt true`.
5. **Readout.** Top log-probabilities of the one token, keyed by stripped token text; only the option letters count. Each is divided by T = 2.465 and softmaxed over the letters; a letter missing from the top list gets 0. `chooser_sampling` 1 (default) draws from these probabilities with the chooser's RNG so residents vary; 0 takes the argmax.
6. **Apply.** `world.apply_choice(id, {id, kind}, entry)`, the same checks as `apply_thoughts()`: `ready_for_decision` again, the action must be in the entry's `offered_actions` and pass `_can_do` and `_has_action_route` live, a goal id must be in the ledger and pass `_ledger_action_for` (`validate_proposal`) and its legacy step must pass the same checks, the visitor-rustle sequence must still match. Then `_ledger_record_step` (goals) and `_choose`.
7. **Thought.** An applied action or goal (not "continue") goes into `pending_thoughts` and `_request_thoughts()` starts at once if a brain slot is free. In chooser mode that request is built from `perception(..., only_ids)` for waiting decisions only, each entry marked `chosen_action {id, label, kind, serial}`; `GladeBrain` then lists only that choice and adds `CHOSEN_NOTE` ("do not choose, write the thought"). `thinking_style`, `prompt_form` and `request_concurrency` work as before (several waiting decisions can share one request in "All together"). The reply is applied by `apply_chosen_thoughts()`: its action is ignored, the usual freshness and repeat rules apply, and a thought is dropped if a newer chooser decision for that resident was applied since (`chooser_serial`) or the resident's recent thoughts changed.

## Continue and check-ins

The world still runs an open goal's steps itself (`_continue_active_goals`, every tick, no model). With the chooser on and answering (`world.chooser_checkins`), an open goal pauses at a step boundary for a soft check-in when the sky changed since the last check or `GOAL_CHECKIN_MINUTES` (120 world minutes) passed since the goal started or was last checked. The resident is then left ready and listed in `goal_checkin_due`, and the chooser sees "Continue: ..." first. Continue runs the next step through `_continue_goal_step` (same validation) and restarts the check-in clock; any other accepted pick abandons the goal cleanly (`_abandon_goal`, reason "something else came up", cooldown and memory line) before the new pick runs. Hard interrupts (hunger 70+, Wolfy, 6 hours open, two failed steps) still abandon in the world before any check-in. When the chooser is off or failing, `chooser_checkins` is false, `goal_checkin_due` is cleared and goals run on as before.

More soft check-in reasons (2026-11-30, `tests/goal_checkin_smoke.gd`), all behind the Settings "On events" box (`chooser_checkin_weather`, which also covers weather): "night fell" when the clock passes 20:00 (`NIGHTFALL_MINUTE`) since the last check, "dawn came" at 06:00 for nocturnal residents instead, and "<Name> came by" when a friend (bond score `FRIEND_BOND` 3+) comes within `FRIEND_NEAR_DISTANCE` (96 px) since the previous step boundary. The friend look runs at every step boundary, so the first boundary of a goal only notes who is near, and a friend who stays near is news once.

**Continue hysteresis.** The continue option carries a `weight`: `continue_weight(commitment) = CONTINUE_SWITCH_COST (1.5) x (1 + CONTINUE_COMMITMENT_WEIGHT (2) x commitment)`, so 1.5 at the start of a goal and 4.5 with its last step to go; "Keep sleeping" carries the plain 1.5. `GladeChooser.weigh` multiplies each calibrated probability by its option's weight and renormalises before the pick (argmax or sampled); the outcome keeps both `probabilities` (weighted) and `model_probabilities` (as the model gave them) for the trace. The model still decides: a weight only tips near ties, and an option the model strongly prefers still wins. Numbers are proposals to tune in play.

## Sleep check-ins and the next-decision button

A sleeper (`world.is_sleeping`: a rest intent from `NeedsTraits.REST_INTENTS`, not travelling, still resting) is not asked for thoughts: a pick that sends someone to rest queues no thought, and `_chosen_thought_context()` drops pending thoughts of sleepers, so no bubble, no stale mark and no failed freshness. With the chooser answering, the world still opens a soft check-in (`sleep_checkin_due`) every `SLEEP_CHECKIN_MINUTES` (30, a constant) and at once for Wolfy near, hunger at the interrupt level (each threat asks once until it clears), the rain beginning, an unread note arriving, or 06:00 for day sleepers. The chooser sees "Keep sleeping" (the continue option, `sleep: true`) first, then the legal actions. Keeping it changes nothing; any other pick goes through `apply_choice` validation and wakes the resident, with no authored wake routine. Test: `tests/sleep_checkin_smoke.gd`.

The bolt button beside Dev tools shows the next target using `world.peek_next_decision()`, which shares `_waiting_in_order()` with the real request but continues no goal and does not move the rotation (it approximates residents whose open goal runs on by their having an open goal and no check-in due), or the resident being decided when a request is in flight (`chooser.current_id()`). Test: `tests/next_decision_button_smoke.gd`.

## Fallback and failures (nothing invented)

- **Chooser off** (default): the old Qwen-only path is untouched; Qwen picks and writes as before.
- **Chooser on but unreachable**: the request fails (5 s HTTP timeout, or connection refused), the outcome is recorded as `failed`, the queue is dropped and the server is not asked again for 15 s. No resident gets a decision and Qwen does not take over choosing; residents mid-goal keep running their steps (check-ins stop). The status line shows "Chooser unavailable: ...".
- **Refused pick**: recorded in `glade.chooser_outcomes` (last 40) and the chooser trace, `last_action_result` says why, nothing is substituted, no thought is asked for, and the resident is asked again on a later tick.
- **Trace**: `user://inference-traces/chooser-latest.txt` holds the latest prompt, raw reply, outcome with probabilities and latency, and the recent outcomes. The thought writer keeps its own `latest.txt`.

## Settings

`GladeBrain.DEFAULTS`: `chooser_enabled` false, `chooser_url` `http://127.0.0.1:11440` (loopback with a port only, `GladeChooser.valid_url`), `chooser_sampling` 1, `chooser_interval` 3.0. Saved with the other settings; the Settings panel has the checkbox and a URL, picks and interval row. The chooser runs even with the thought model set to Unavailable (residents then move without thoughts).

## Server

`tools/start_chooser.ps1` starts `F:\GnomeWorld\llama.cpp\bin\llama-server.exe` with the Q4_K_M model, `--host 127.0.0.1 --port 11440 -ngl 99 -c 4096 --parallel 1 --cache-ram 512 --no-webui`, logs and pid in `.development\chooser\`, and waits for `/health`. `tools/stop_chooser.ps1` stops it. One slot and one request in flight. Measured live (see the In-game chooser section of the results note): about 1.5 GB VRAM, 257 ms p50 per decision from Godot. **Prompt caching gives nothing for this model**: Decider 2B is Qwen3.5-based and its recurrent layers cannot resume from a shared prefix, so every request evaluates the whole prompt (about 210 ms for 530 tokens) even though the resident's stable lines come first. `cache_prompt` and a small `--cache-ram` are left on because they cost nothing; reordering the prompt for the cache is not worth doing.

## Tick rate

One decision per 3 s and about 0.2 s per decision leaves the GPU mostly to Qwen (1.8 s per thought). A typical action lasts 15 to 75 world minutes, so with a dozen residents most ticks find someone waiting; a lower interval only helps when many residents wait at once. Thoughts lag behind decisions when Qwen is slower than the chooser; only the newest decision per resident waits for a thought.

## Not done yet

- **Per-concern choosers** (for example a separate social or safety question) and **micro-decisions** (which companion, which item, which bed): one question per decision only, and `social` picks no companion (the world's default pairing applies).
- Soft check-ins on a menace short of the hard rule; per-goal interrupt rules in data.
- A Settings "test chooser" button and an on-screen probability view; picks show only in the trace.
- A full play session with the chooser and Qwen running together in the windowed game (the live check ran the chooser path headless, without Qwen); see the In-game chooser section of [decision-bench-results.md](decision-bench-results.md).

## Open goal and current action in the thought request; the Environment tab

Every thought-request entry carries `open_goal` (`{label, step, of, doing}` from `world.open_goal_summary()`, or `{label: "no open goal"}`) and `current_action` (the action's label, or "none"). `GladeBrain._prompt_context` keeps both in `world_context` in every mode and prompt form; the prose form (`ContextNarrator`) writes "Open goal: <label>, step n of m (<step>)." or "No open goal." plus "Current action: <label>.". The Environment tab in character details (`glade.environment_lines()`) lists, in size 9 text, what the thought writer's prompt builder and the chooser receive for the selected resident: `perception()` for that resident, run through `_prompt_context` in the current prompt form, and `chooser_options()` plus `GladeChooser.state_paragraph()`. Credentials are removed with `GladeBrain.redact_credentials()` (the trace redaction). Test: `tests/environment_context_smoke.gd`.

## Live session with Qwen and the chooser together (2026-11-30)

`tools/live_session.gd` runs the real game scene (`glade.tscn`) headless with both models live (Qwen3 4B on Ollama for thoughts, Decider 2B on llama-server choosing every 3 s) and writes `.development/live-session/report.json`. Kevin chose a headless run with a report over a windowed session.

15 real minutes, 1,636 game minutes (about 27 game hours), 18 residents:

- **299 chooser decisions: 297 applied, 2 refused, 0 failed; p50 282 ms.** Every resident decided 10 to 22 times. 198 picks were plain actions, 88 ledger goals, 13 "continue" at check-ins. Refusals: `social` no longer allowed at the moment of applying, and `core.rest_by_pond` (its step has no executor yet, known).
- **231 thoughts** across all 18 residents, in character (Fen's frog bigger than his hat, Juni and Rowan, Marigold's winter bloom, Pebble's warm stone).
- **Bug found and fixed:** `activity()` crashed when a resident walked to a place missing from its name list (pebble pushes, and since today the ferry dock, Burrowes garden and talking to a person). Now falls back; `tests/activity_text_smoke.gd`.
- **Crafts and talk were never chosen.** In 299 decisions not one craft (quilt, story pages, warm stones, winter flower, punt, nor the new bio crafts) and not one talk option was picked, although they are offered. The picks are dominated by `fern`, `forage`, `den`, `survey_habitat`, `social` and the generic core goals. Decider's probabilities favour the familiar everyday options. Personal goals were picked 25 times in all (`wolfy.patrol_the_ridge`, `juni.sit_by_the_window`, `hazel.tell_a_story`...).
- **Repetition:** 30 of 231 thoughts contain "last time" and 18 "remember": Qwen copies the item recollection hints (`ITEM_RECOLLECTIONS`, for example "I remember how sweet the berries were last time"), sometimes word for word (Rowan).

**Follow-ups (Kevin's choices, same day):**
- **Novelty weight:** `GladeWorld.novelty_weight()` gives each resident's own pursuits (crafts, `talk_<id>`, `catch_mouse`, goals in the `personal` and `habitat` categories) a chooser weight of up to 3x (`NOVELTY_MAX`) when not started for 12 game hours (`NOVELTY_MINUTES`), falling to 1x right after and growing back linearly. It rides on the same `weight` field as the continue hysteresis, so the Decider's probabilities are multiplied, renormalised and still drawn from: nothing is forced. `last_done_minute` is not saved; after a reopen everything is fresh. Test: `tests/novelty_weight_smoke.gd`.
- **Recollections:** `ITEM_RECOLLECTIONS` are now plain facts ("Berries from the patch were sweet before.") and reach the prompt only one 3-hour window in three (`recent_memories(actor, true)`); the journal still always shows them.
- Not yet re-measured live; a second live session should show whether crafts and talks now get chosen and whether "last time" fades.

## Companion pick (2026-11-30)

Kevin chose to build the companion micro-decision. When a chooser pick that runs `social` is applied (the action or a goal whose step is `social`) and the resident knows at least two neighbours who could come to the stump, `glade.gd` asks the chooser a second question, "Who should this resident sit with at the meeting stump?", with one option per neighbour ("Sit with Tobias", familiarity shown; weight 1.5 for anyone other than last time's companion). `GladeWorld.apply_companion_choice()` accepts only an offered neighbour while the resident is still going to socialise, and sets `preferred_companion_id`, the same preference a thought-writer reply can set. The meeting itself still needs both to be at the stump. No thought is written for this pick. Test: `tests/companion_pick_smoke.gd`.


## Second live session, after the overnight additions (2026-12-01)

Headless `tools/live_session.gd`, 12 real minutes, 1,309 game minutes (morning to evening of day one), 20 residents, scratch APPDATA. **255 decisions: 251 applied, 4 refused, 0 failed; p50 255 ms. 183 thoughts.** No script errors.

- New actions picked: `drink` 10 times (offered to anyone at thirst 35+). `talk_<id>` was picked 3 times (none in the first session), so the novelty weight helps a little.
- Still never picked: every personal craft and every other overnight action (bread, post round, playground, story evening, lane lanterns, remedies, Rowan's window, Tobias's punt and bloom). Several had no chance in this window (no letters waiting, no remedies on the shelf, the punt unmended, no spring rain, evening only began at the end), but bread and the playground were open all day. The picks are still dominated by `social` (51), `den` (41), `fern` (32), `survey_habitat` (29) and `brook` (19).
- Refusals: personal goals whose step is `social` once the stump visit was no longer allowed (Hazel twice, Grum), and Pip's lookout goal.
- Thoughts pick up the context: Fen drinks at the brook while looking for his big frog, Grum hums about the singing vein, Pebble looks for a warm stone, Juni hopes Rowan will peek out.
- Reading: the Decider's prior for everyday options outweighs the 3x novelty weight. Options if Kevin wants the personal actions to show up: a higher `NOVELTY_MAX` for owned actions, listing personal options first in the chooser prompt, or offering fewer generic options when a personal one is open. Not changed overnight (it is a tuning call).
