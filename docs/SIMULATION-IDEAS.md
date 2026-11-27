# Wild Deep simulation ideas

This is a brainstorm backlog, not a promise to ship every item. Ideas favor observable cause and effect, quiet player agency, short visits, and a complete offline simulation. Each feature should remain small enough to test in a save, a return visit, and an ordinary offline day.

## Design notes

- Favor a few readable choices whose consequences persist over many visits over a large menu of shallow actions. The [GDC talk on meaningful choice in level design](https://www.gdcvault.com/play/1020570/Level-Design-in-a-Day) connects choice to agency and the space of possibilities.
- Make systemic changes visible through the world, resident behavior, and the journal. GameFlow research describes affordances as a way to design gameful experiences ([ANU research repository](https://openresearch-repository.anu.edu.au/entities/publication/8d23343a-245b-47e9-908c-7cb0fe1bf8bd)).
- Keep revisiting text and adjusting simulation speed available to players; both are recommended by the [Game Accessibility Guidelines](https://gameaccessibilityguidelines.com/full-list/).
- These are design inferences for Gnome World, not claims that any one mechanic guarantees engagement.

## Twenty candidate improvements

1. **Seasonal woodland cycle.** Let the canopy, ground accents, food availability, and residents' routines shift through a slow, saved season calendar. The season should add variation without making the grove feel lost or punishing.
2. **Gentle weather.** Add occasional rain, mist, and clear spells with visible cues, optional ambience, and deterministic offline outcomes. Keep weather from blocking ordinary routes.
3. **Weather memory.** Let residents recall a memorable storm, first frost, or warm rain and mention it naturally in later thoughts or journals.
4. **Forage regrowth.** Make berry patches and insect habitats recover over time, show their state, and let residents avoid repeatedly exhausting one source.
5. **Habitat stewardship.** Allow residents to spread seeds, clear a blocked stream edge, or leave a habitat healthier; show durable changes in the corresponding region.
6. **Resident relationships.** Track a few reciprocal bonds from repeated meetings, gifts, and shared activities, and use them to choose who seeks whom out.
7. **Shared memories.** Let a resident who witnessed a specific event tell a companion about it later, with clear provenance and no invented event details.
8. **Small resident projects.** Give two residents a multi-day shared intention, such as restoring a footpath or preparing a picnic, with visible intermediate stages.
9. **Visitor keepsakes.** Let the visitor leave one named object at a reachable place; residents can notice, use, and remember it, and the object persists.
10. **Resident-made traces.** Show temporary footprints, tiny forage marks, or moved twigs after activity, then let them fade so the world feels lived in without clutter.
11. **Sightings scrapbook.** Save first visits to regions and notable resident moments as replayable entries with a small image or location marker.
12. **Gentle daily forecast.** Let the noticeboard summarize likely activities or weather with uncertainty, so a short visit can have a clear reason to return.
13. **Region soundscapes.** Blend quiet, distinct ambience by region and time of day, with independent volume and mute settings.
14. **Wildlife chorus.** Add small offline birds, insects, and frogs as habitat cues whose presence responds to season and time.
15. **Resident schedule card.** Show a compact, approximate day plan and current intent, helping visitors find residents without making the simulation feel clockwork-perfect.
16. **Return visit map pins.** Mark places that changed during absence and let the visitor jump to each one from the return recap.
17. **Conversation topics from events.** Offer a few grounded topics based on shared memories, notes, or nearby objects; choices can update a relationship or journal fact.
18. **Quiet observation mode.** Add an optional camera drift and subdued interface mode for watching the grove, with direct controls always available to stop it.
19. **Seasonal garden variety.** Let the existing garden support a small rotation of crops with distinct growth cues and meal uses, all readable tile by tile.
20. **World history atlas.** Present a browsable, dated record of region discoveries, resident milestones, and visitor contributions that survives save upgrades.

## First candidate slices

### Bundle: A living local grove

Bundle three related, independently verifiable slices: weather visuals; forage patch recovery; and a compact reciprocal relationship record. Keep each slice's checks focused on its own behavior and save compatibility. Run the full glade smoke suite once once the bundle is integrated rather than after every small slice. Keep all three deterministic and offline, and reassess any further expansion against the main design brief and the board before implementation.
