# Daylight cast layer

The glade draws static finite casts through one `GladeDaylightCastLayer`. Keep cast entries keyed and unchanged registrations as no-ops; queue a redraw only when a cast or the clock-driven sun changes. This avoids adding a shadow `CanvasItem` to every prop and avoids rebuilding static casts during routine world refreshes.

All scenery layers share one cached `TileSet` whose atlas textures remove only confirmed baked contact-oval palette pixels. Do not trim generic bottom rows: roots, feet, and object bases occupy those pixels. When another asset needs cleanup, inspect the native atlas region and remove an exact mark mask while preserving the source asset and its native scale.

Residents use their current 32 px animation frame as a directional underlay and update its shear from the same sun angle. Water, trails, ground, and empty garden beds do not cast; crop sprites can. Keep the lantern's point light and local occluder independent of the broad daylight cast pass.

Verified with the GNOME-4 shadow smoke test and native 1200 × 760 daylight / 1600 × 900 night captures, November 25, 2026.

**Grounding (2026-11-30):** `GladeTerrain._register_daylight_cast` moves every registered cast's pivot to the lowest opaque row of its art region (cached per atlas region), keeping the texture where the caller placed it, so a cast starts where the object meets the ground. Callers still pass their old origin and offset.
