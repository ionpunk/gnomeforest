# Tree art candidates

Right-click a tree to browse and pick candidate sprites (#201). `scripts/glade_tree_art.gd` mirrors the village chooser (`GladeVillage`), but finds candidates by listing a folder instead of reading an index.

- **Kind = atlas slot.** Every tree stamped from the same 96x96 atlas slot shares art, named `tree_<forest|terrain>_<col>_<row>` (slot x/32, y/32). The menu header shows the kind, which is also the folder name.
- **Where candidates live.** `art/trees/candidates/<kind>/<name>.png`. No such folders existed when this landed, so every tree currently shows "No candidates yet". Dropping PNGs in is enough; sorted file names are the look names.
- **Choice.** Stored by file name in `user://tree_art_choices.json`. A choice whose file is gone reads as the original atlas art.
- **Only the texture changes.** The sprite's texture and offset swap. Pivots, navigation footprints, occluders and the daylight shadow keep the original slot, so placement never moves. A candidate of another height stays anchored on the trunk base (bottom centre of the slot). The cast shadow still follows the original silhouette.
- **Rejecting.** The menu's "Reject look..." asks for confirmation, then moves the PNG to `art/trees/candidates/rejected/<kind>/` (with a `.gdignore` so Godot skips it). Nothing is deleted; move a file back by hand to restore it. Rejecting the selected look reverts to the original art.
- **Gotcha.** Moving files needs a writable `res://`, so rejecting works from the editor or a source checkout, not an exported build.
