# GnomeForest — Godot restart design document

- **Status** · Proposed restart handoff, 2026-11-18
- **Working title** · GnomeForest
- **Setting** · The Wild Deep
- **Genre** · A quiet, persistent 2D observation and simulation game
- **Audience** · Players who enjoy short visits to cozy worlds and discovering what happened between visits
- **Target** · [ASSUMPTION] Windows desktop for the first playable.

## Brief

Start with a playable glade where Hans the Gnome follows his own day. Himp the Gnome's brain is powered by an API-linked inference ai. A visitor can leave a note, and the world remembers the visit after a restart. This should work with either a local model or cloud ai API. He has new thoughts on a timer, configurable in settings (frequent if local model, less frequent if ai model would be a typical users choice).

**Setting**

The setting is a deep forest, where Himp has a small mushroom hut and a garden. There are various other forest animal NPCs, that should also have thought patterns (thoughts for each character can possibly be done in parellel, with a single inference call).

Himp should be aware of his surroundings, be able to interact with items and NPCs. NPCs should be able to eat food in the forest, and interact with eachother. We are building a little forest grove simulator with a rich world, and with inference powering the brains of the creatures. A decision engine like [Laya](https://github.com/NandhaKishorM/laya) could be used.

Residents are autonomous and inference-driven. Purposeful resident thoughts, work, travel, social choices, and reactions should come from a configured local or cloud inference model, with the simulation validating any proposed action against current world state. Do not replace missing or failed inference with authored offline worker routines or fallback thought pools. Keep the game itself loadable and usable offline for visitor controls, observation, world management, and saved data; when no inference source is available, communicate that state instead of fabricating resident decisions.

For Cloud inference, the player supplies the provider-compatible HTTPS endpoint and exact model in settings (the current setup uses an OpenCode-compatible API with DeepSeek). Do not assume a universally hosted model or put credentials in saved settings or world data.

**Art**

Build the Wild Deep as a top-down pixel-art world on a 32 × 32 pixel tile grid. Use Stardew Valley as a visual reference for readable terrain, winding paths, and layered scenery. Use original art and layouts for the glade.

Aim for 32 × 32 pixel character sprites. Small items such as coins, vegetables, and leaves can use smaller sprites. Use `spritegen` with the installed ComfyUI 0.46.0, SDXL Base, and the Pixel Art XL LoRA for every new sprite. The command generates larger sources with the same aspect ratio, keys the flat background, downsamples to the exact final dimensions, uses edge matting to remove background fringe, and catches isolated stray pixels. Do not crop, quantize, remap palettes, or redraw the generated subject. **NEVER ENLARGE PIXEL GRAPHICS.** Keep the raw source and final sprite separate and inspect the final sprite at native size.

All visible game art, including characters, animation frames, effects, and interface illustrations, should use the same pixel-art style. If the current local workflow cannot produce usable pixel-art animation, do not substitute vector-drawn or otherwise non-pixel animation as a finished asset. Note the affected asset and the workflow tried in [TODO.md](../TODO.md) so Kevin can decide on options. Temporary exceptions must be flagged there and tracked for replacement.
For the local ComfyUI launch and model details, follow the [forest sprite workflow](FOREST-SPRITES.md) and [SpriteGenerator](../SpriteGenerator/README.md). Generate through the local API, one GPU job at a time; raw outputs go under `.development/`.
