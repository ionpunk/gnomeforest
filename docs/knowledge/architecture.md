# Runtime architecture map

This is a navigation aid, not a replacement for source or the design brief. Update it when system ownership changes.

| Concern | Main owner | What it owns |
| --- | --- | --- |
| Project and scene entry | `project.godot`, `glade.tscn` | Godot configuration and the playable scene composition. |
| Simulation | `scripts/world.gd` | Resident state transitions, validated activity-target proposals, interactions, pathfinding, bounded return catch-up, item acquisition/use, inventory slots, perception for inference, and world-state serialization. |
| Resident state and visuals | `scripts/resident.gd` | A resident's identity, needs, activity, current and saved thought history, fading live thought bubble, memories, route state, and sprite animation. |
| Terrain and props | `scripts/glade_terrain.gd`, `scripts/glade_route_props.gd` | Tile layers, landmarks and state cues, plus bridge/lookout scenery. |
| Visitor interface coordinator | `scripts/glade.gd` | HUD, resident details and journal UI, thought timer, and coordination between the world, camera, inference, settings, and developer tools. |
| Settings | `scripts/glade_settings_panel.gd`, `scripts/credential_store.gd` | Settings dialog, inference test request and diagnostics, optional Windows Credential Manager storage, and saved inference/audio preferences. Signals report applied settings and verified inference sources to the coordinator. |
| Developer tools | `scripts/glade_dev_tools.gd` | Manual weather and sun-angle controls, including transient world overrides and the developer-tools panel. |
| Map overview | `scripts/glade_minimap.gd` | Named region blocks, route lines, landmark/resident markers, camera viewport, and click-to-pan. |
| Camera | `scripts/glade_camera.gd` | Pan, zoom, bounds, minimap focus, and resident follow. |
| Inference adapter | `scripts/brain.gd` | One batched chat-completions request for the cast, endpoint validation, response parsing, and in-memory secret use. Credential Manager lookup/storage belongs to the settings panel and credential store; the simulation validates proposed actions. |
| Persistence | `scripts/journal.gd` | Alternating JSON save slots, revision selection, and basic file/JSON recovery. The world owns the serialized game data. |
| Evidence | `tests/glade_smoke.gd`, `tools/capture_glade.gd` | Offline simulation and scene smoke checks, plus native viewport capture. |

The map, route definitions, landmarks, and pathfinding currently meet in `scripts/world.gd` and `scripts/glade_terrain.gd`; coordinate changes should be reviewed across both. See [ONBOARDING.md](../ONBOARDING.md) for the broader current-playable audit and [DEVELOPMENT.md](../DEVELOPMENT.md) for isolated verification commands.

## Resident decision ticks

The timer batches residents who have finished their prior action. A model chooses one offered action ID per resident and may supply an inner thought. World owns pathfinding, target validation, arrival effects and time at the destination. One decision can cover walking to the garden and tending it. A longer plan uses subsequent ticks, informed by the last action result, world facts and thought history.

Keep action offers and live eligibility checks together when adding activities. Apply valid actions independently of repeated thought text. Missing entries and unusable choices leave residents waiting. Finishing approved work or catching up a save may advance physical state. Neither creates another decision or writes dialogue. Only accepted model text enters current thoughts and history. Allow hunger to change during a request and recheck the selected action against live needs, schedule, target, and route before starting it. Reading a visitor note records the visit and read status. Previously saved replies remain visible. Use the live-reply smoke to verify decisions through the actual timer, transport, simulation and UI.
