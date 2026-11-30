# Field mice (2026-11-30)

Kevin: mice scurrying for the wolf, fox and cat to catch, more like the fireflies and dragonflies than real characters.

- `scripts/field_mice.gd`: nine code-drawn mice (no image asset), three on each hunter's patrol ground: Scratchy's birch trail, Wolfy's Rocky Ridge cairn, Rowan's Berry Thicket path. A mouse dashes a short way (never into water), stops to sniff, dashes again. About all day and night.
- Prey stock per ground in `GladeWorld.PREY_MAX` (`mouse_birch_trail`, `mouse_ridge_cairn`, `mouse_thicket_path`, 3 each), regrowing one every 120 game minutes, saved with the other prey; a caught mouse disappears from its ground.
- `catch_mouse` ("Stalking a field mouse along the trail", 16 min) is offered to the three hunters only, when hunger is 30 or more and their ground still has a mouse. The world validates it like any pick; on arrival a mouse is taken and hunger eases. Nothing hunts unless the model or chooser picks it.
- Residents near mice are told about them (awareness kind `mice`, "field mice").
- Test: `tests/field_mice_smoke.gd`.
