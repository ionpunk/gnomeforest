# Project knowledge

Use this folder for durable technical knowledge that should survive individual implementation tasks.

## Sources of truth

- [Design brief](../BRIEF.md): game intent, setting, and art direction.
- [TODO.md](../../TODO.md) holds open bug reports and game changes; git history holds what was done.
- [Architecture map](architecture.md): current ownership of the main runtime systems.
- [Resident inventory contract](resident-inventory.md): item definitions, slots, use validation, persistence, and the GNOME-97 boundary.
- [Garden soil and crop cadence](garden-soil.md): bed mapping, moisture cadence, seasonal crop identities, and saved offline simulation.
- [Scenery depth and weather impacts](scenery-depth.md): proposed feet-based sorting, foreground fades, and impact surfaces.
- [Situational awareness](situational-awareness.md): the compact surroundings summary residents' thoughts receive, and how to add new kinds.
- [Local animation experiments](animation-experiments.md): which local generation routes produced walk sheets, with settings and results.
- [Biped walk-sheet method](biped-sheet-method.md): the adopted local route for gnome and person walk sheets, with the tool in `tools/biped_sheets/`.
- [Animal walk-sheet research](animal-sheet-research.md): web research on routes for quadruped and creature walk sheets, ranked, with a first test.
- [Gotchas](gotchas.md): verified pitfalls, causes, and practical fixes.
- [Decisions](../decisions/README.md): cross-cutting choices and their rationale.

## Updating this knowledge

- Keep this index short and link to one canonical home for each fact.
- Add a gotcha when a verified issue or constraint is likely to surprise someone again. Include a source or verification date; remove or update it when the cause changes.
- Write a decision note only for a choice that affects multiple features or future implementation. Link the relevant code or design source and update its status when superseded.
- Keep task outcomes in git commit messages and `TODO.md`, not here.
- Treat code and current tests as evidence for implementation details. If this index conflicts with them, correct the index.
- Do not store API keys, personal data, or local machine secrets here.
