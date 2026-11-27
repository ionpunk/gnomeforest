# ADR-002: Keep cloud credentials out of game saves

- **Status:** Accepted
- **Recorded:** 2026-11-20
- **Source:** [Project constraints](../../AGENTS.md), `scripts/brain.gd`

## Context

The game can optionally call a cloud chat-completions provider. Local settings and world saves persist across visits, so storing a provider key in either would extend its exposure beyond the active session.

## Decision

Never write cloud credentials to saved settings, world state, logs, inference traces, or documentation. On Windows, the visitor may opt in to remembering a key through Windows Credential Manager. Otherwise the key remains in memory for the active application session. On platforms without a supported credential store, the key is session-only.

## Consequences

- A visitor who does not opt in to Credential Manager must enter the key again after restarting the game.
- Save-format changes must not add a credential field.
- Cloud requests must continue to work without a key for providers that do not require one.
