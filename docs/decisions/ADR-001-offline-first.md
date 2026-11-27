# ADR-001: Offline access and bounded model proposals

- **Status:** Superseded on 2026-11-25 by the inference-driven resident behavior constraint in [AGENTS.md](../../AGENTS.md) and the [design brief](../BRIEF.md)
- **Recorded:** 2026-11-20
- **Source:** [Project constraints](../../AGENTS.md), [design brief](../BRIEF.md), `scripts/world.gd`, `scripts/brain.gd`

## Context

The grove should remain playable when inference is disabled, unavailable, or slow. Inference can enrich resident thoughts and suggest actions, but its response is external and cannot be trusted as current world state.

## Original decision (superseded)

The original decision treated authored resident routines as the offline baseline. That behavior is no longer permitted.

## Current direction

Keep visitor controls, observation, world management, and saves usable offline. Resident thoughts and purposeful actions must come from configured local or cloud inference. Treat model replies as proposals limited to offered actions, and validate them against current world state before changing resident behavior. When no source is available, report that state without inventing resident decisions.

## Consequences

- The simulation owns world state, routes, needs, interactions, saves, and validation.
- Offline availability applies to the visitor-facing game and saved data, not autonomous resident behavior.
- Model output must not invent available items, characters, or action IDs.
- New resident behavior must remain inference-driven and preserve independent world validation.
