# GnomeForest

A quiet, persistent 2D grove simulator in the Wild Deep, built in Godot 4.7. The [design brief](docs/BRIEF.md) defines the game. See the [README](README.md) for controls, settings and verification commands.

## Workflow

Kevin sends targeted bug reports and game changes in chat. There is no autonomous development loop, no GitHub board and no ticket system. GnomeForest descends from the retired GnomeWorld project.

- Record each request in [TODO.md](TODO.md) (open items on top, finished items moved to Done with a one-line outcome).
- Work directly on `main` in this folder. Commit locally after each finished change, with a message describing the player-visible result. Git history is the version record and the way to roll back. `origin` is https://github.com/ionpunk/gnomeforest, used only as a cloud backup: push when Kevin asks or after a meaningful milestone, not after every commit. No issues, boards or PR workflow.
- Ask Kevin when a decision is his, such as art direction, design intent or a trade-off. Do not guess.
- Verify with the Godot CLI and the smoke tests in `tests/` ([README](README.md#verify)). Do not use desktop automation.
- Record durable design decisions and gotchas in [project knowledge](docs/knowledge/README.md), which also maps the memory layers.
- Learn on close: when a change finishes, add or update one knowledge file in the same commit if it taught us something non-obvious.
- Record negative results: what was tried and rejected, with the reason and what would justify a retry (format in the knowledge README).

## Game constraints

Local inference drives resident thoughts and purposeful behavior. Validate proposals against the current world. Never replace missing inference with authored routines or fallback thoughts. Preserve offline observation, controls, world management and saves. Keep credentials out of saves, logs and docs.

Generate new sprites with `SpriteGenerator/spritegen.cmd` ([guide](SpriteGenerator/README.md), [workflow](docs/FOREST-SPRITES.md), [ADR-003](docs/decisions/ADR-003-local-development-inference.md)). Never enlarge pixel graphics. Note any intentional placeholder landmark or region art in TODO.md with the intended reskin.

## Layout

`scripts/` game code · `art/`, `audio/`, `resources/` assets · `tests/` Godot smoke tests · `tools/` sprite and audio helpers · `SpriteGenerator/` sprite CLI · `docs/` brief, sprite notes, decisions, knowledge · `.development/` ignored scratch output.
