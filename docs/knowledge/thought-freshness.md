# Thought freshness per inference cycle

Each inference cycle gives every requested resident one of four outcomes, so a quiet cycle can be told apart from a broken one. Outcomes are derived from data that already exists; they never change which thoughts are applied.

- **fresh**: every sentence is new against the resident's recent thoughts. Set in `GladeWorld.apply_thoughts` as `outcome.freshness`.
- **repeated**: a valid reply made only of earlier sentences; the game rejects it.
- **partial**: some sentences were new (the whole thought is kept), or the repeat retry failed or came back unchanged so the first answer was kept. The second case comes from `GladeBrain.kept_first_answer`, which lists residents whose final thought still equals the repeated first answer.
- **failed**: the entry was missing or not an object with a string thought, or the whole request failed (`finished` with an outcome other than "Model connected"). `Glade._record_thought_freshness` marks every requested resident failed and keeps the reason.

A reply that is only stale because the world moved during inference gets no freshness (the world state, not the model, was the cause).

The player sees it in the portrait tooltip (gold name for fresh), one muted line under the current thought in the resident panel, and a `[state]` tag per resident in the inference trace. `thought_freshness` is overwritten every cycle and is not saved.

Gotcha: `tools/run_smoke.ps1` is untracked in the main checkout, so a fresh worktree must copy it. Parallel full-suite runs share the machine and can time out network-based smokes.

Test: `tests/thought_freshness_smoke.gd` (canned replies only).
