# ADR-003: Local inference for sprites and resident thoughts

- **Status:** Accepted
- **Recorded:** 2026-11-20, trimmed 2026-11-27
- **Scope:** The Windows workstation and the game's optional local model setting

## Context

The GTX 1080 has 8 GB of VRAM. ComfyUI 0.46.0 with CUDA 12.6, SDXL Base and Pixel Art XL renders a 768 × 768 oak in about 65 seconds and uses most of the card. A 27B Bonsai build could not complete the six-resident request within the tested bound, so it is not an in-game source.

## Decision

### Sprite generation

Reserve the GPU for one inference workload at a time. Use the installed ComfyUI 0.46.0 with SDXL Base + Pixel Art XL for every new sprite, through `SpriteGenerator/spritegen.cmd` or the [forest sprite workflow](../FOREST-SPRITES.md). Post-generation work is limited to flat-background removal, downsampling, edge matting to remove background fringe, and catching isolated stray pixels. Do not crop, quantize, remap palettes, or redraw the generated subject. **NEVER ENLARGE PIXEL GRAPHICS.** Keep raw and final outputs under `.development/` and inspect at native size. Author terrain transitions through the game's existing tools.

### In-game model

Keep Qwen3 4B Instruct 2507 on Ollama as the optional local starter. Resident thoughts and purposeful actions remain inference-driven: do not add authored offline routines or fallback thought pools. The game expects `/v1/chat/completions` with one JSON object keyed by resident ID. It allows one request in flight, uses a 60-second timeout, and defaults to 15 seconds for Local and 120 seconds for Cloud. [Game client](../../scripts/brain.gd)

## Evidence (November 23, 2026)

On an i7-8700K, 48 GB RAM and the GTX 1080, `qwen3:4b-instruct-2507-q4_K_M` accepted the game's `max_completion_tokens` and `response_format: {"type":"json_object"}` request without credentials. After model load, three real batches over all six residents completed in 5.7–5.8 seconds each, each with a non-empty thought per resident. The first request, which loads the model, took 56.4 seconds, so Settings' local Test inference allows 60 seconds while Cloud diagnostics keep their 15-second bound. The model repeated several thoughts across unchanged-world batches, so treat its variety as limited and its output as proposals. The world still validates actions.

Cloud key controls appear only when Cloud is selected as the preferred or fallback source. Local endpoints and diagnostics never touch Windows Credential Manager or send the Cloud key.

Revisit another candidate only after repeated real Godot batch checks produce a usable thought for every resident, stay within supplied context and offered actions, and return comfortably within the chosen interval, including with busy, resting and hungry residents, world changes in flight, and endpoint failure. Preserve simulation authority over actions and offline visitor controls, observation, world management and saves.
