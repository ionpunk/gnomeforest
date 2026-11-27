# Scenery depth and weather impacts

Proposed for GNOME-24 and the foreground-fade pilot. The current forest stamps trees into terrain layers below residents. The pilot should start with a single veteran tree and Himp's hut.

## Keep residents readable behind scenery

1. Put each pilot prop and the residents under a y-sorted world branch at the same Z index. Anchor the prop at its trunk or foundation and each resident at its feet. Keep the ground layers below that branch. Remove the matching pilot stamps so the sprites appear once. Keep navigation occupancy based on the prop's existing map footprint. Godot sorts items by their Y coordinate within the same Z index. [Godot CanvasItem reference](https://docs.godotengine.org/en/stable/classes/class_canvasitem.html#class-canvasitem-property-y-sort-enabled)
2. Check the nearby resident's feet against the prop's sort anchor and overlap their visible body with the projected canopy or roof. Start with a tight authored coverage rectangle and sample a few resident body points inside the sprite's opaque area to reject blank corners. A small map-cell index can narrow candidates as more props adopt the effect. [Godot Sprite2D reference](https://docs.godotengine.org/en/stable/classes/class_sprite2d.html#class-sprite2d-method-is-pixel-opaque)
3. Fade only the covering sprite while any resident qualifies and restore it when the last one clears. Use the existing pixel texture and animate its alpha. Start with a 0.45 alpha target and short eased transitions. Test approaches from all four directions, transparent corners, simultaneous residents, and the same path with camera follow on.

Stardew Valley's building data documents `FadeWhenBehind` and `SortTileOffset`, which show that the building fade and sort anchor can be authored per asset. The public documentation establishes those building behaviors. The Wild Deep overlap test above is a proposed design. [Stardew Valley building data reference](https://stardewvalleywiki.com/Modding:Buildings)

## Choose an impact surface for rain

The drizzle sprites follow a fixed diagonal down to deterministic impact points and animate a few brief splashes. A heightmap would add little value for the first object-aware pass. Give selected props an authored rain-receiver footprint and a vertical offset, then resolve each impact to the highest applicable surface at its map coordinate. Roofs can produce a small bright splash, leaves can produce a softer break-up, and water can use a ripple. Ground remains the default. For a visible hit on a raised surface, end the rain stroke at the projected receiver point and draw the splash there. Cache receiver lookups by tile so the effect never needs a physics body for individual drops.

## Move the daylight shadows

For GNOME-4, derive the sun angle and shadow length from the existing glade clock. Test one tree casting a shadow that sweeps opposite the left-to-right sun while its local contact shadow stays at the trunk. Godot's directional shadow pass projects infinitely in the light direction. Finite authored or projected pixel silhouettes would give this overhead view direct control over cast length. The hut lantern can use a point light and nearby occluders. Lighting occluders shape light and the foreground fade controls what the visitor can see. [Godot 2D lights and shadows](https://docs.godotengine.org/en/stable/tutorials/2d/2d_lights_and_shadows.html)
