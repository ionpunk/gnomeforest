# GnomeForest plan: goals, needs and a System 1 decision model

Written from Kevin's notes of 2026-11-26, reviewed 2026-11-27. This evolves the current game in slices; it is not a rewrite. The [design brief](BRIEF.md) still governs: residents stay inference-driven, with no authored offline routines or fallback thoughts, and the game stays usable offline.

## Core idea

An LLM writes character thoughts. A fast "System 1" decision model chooses character actions at a faster tick. The world validates every proposal. The game is 2D pixel art in a deep old forest. Characters are a small community of gnomes with differing personalities, plus woodland animals.

## Decisions

- **Evolve, don't rewrite.** Keep existing scripts, saves and smoke tests. Each slice must load legacy saves.
- **Player role.** The player acts through the mailbox: leave a message for a character. The camera, pause, observation, settings and the debug-only dev tools stay. Direct world edits, such as moving items, are removed.
- **Messages become goals.** The LLM reads a message and picks a goal from the goal ledger, or ignores it according to the character's personality. It never invents a goal outside the ledger.
- **Goal chains.** A ledger of goals, each defined as data: its eligible actions, required items or places, and effects. The System 1 model picks every step. Nothing runs without a model. The simulation validates each step against the world. Travel and pathing between steps can be deterministic.
- **Inventory (2026-11-28).** Inventory is five slots with stack limits (raised from two 2026-11-29).
- **Big Five scale (2026-11-28).** Integers out of 5 per trait, written like "neuroticism 3/5" in the model context.
- **First needs (2026-11-28).** Hunger, thirst, fatigue, wanderlust and social need.
- **Goal ledger scope (2026-11-28).** Start with tend garden, mine, forage, rest by pond, socialize and visit mailbox, but design the data format, validation and model offer for a very large ledger of goals and actions.
- **Name.** The game is GnomeForest, set in the Wild Deep. GnomeWorld is its retired ancestor (see README).

## Characters

- **Personality.** Big Five traits stored as fractions, e.g. neuroticism 3/5. They feed the model context and bias goals.
- **Needs.** Status bars for hunger, thirst, fatigue, wanderlust, social need and others. Only hunger exists today.
- **Inventory.** Items such as food and materials. Today it is five slots with stack limits.

## Tiles

- **Scenery:** large trees, buildings.
- **Ground:** path, garden plots, grass, dirt, stone, water.
- **Destructible:** rocks, ore, small trees.

## Open questions

- Which Big Five traits affect which goals.
- Need decay rates.
- System 1 model and tick rate. This depends on the #225 benchmark (Jeff 0.8B, Decider 2B, Qwen3 4B) on the GTX 1080, which sprite generation also uses.
- How many gnomes, with what names and personalities, and the art for them.
