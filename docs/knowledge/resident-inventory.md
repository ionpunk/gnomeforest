# Resident inventory contract

`GladeWorld` owns resident inventory state. Each resident maps item IDs to positive integer quantities. Item definitions are `ResidentItemData` Resources in `resources/items/`; they provide a stable ID, display name, per-item stack limit, acquisition rule, use rule, and optional model action ID. Runtime saves contain only item IDs and quantities, not nested Resources.

Each resident has **five slots** (raised from two on 2026-11-29 so recipe-style goals can carry several ingredients), with one occupied slot per distinct item ID. The item-specific maximum stack is two for the current items. Use `can_add_inventory_item()` before consuming a world resource, then `try_add_inventory_item()`; a full slot or stack rejects the whole addition. Use `try_remove_inventory_item()` for consumption. The resident Inventory tab and inference context show slot use, item names, quantities, and use rules.

## Current items

- **Packed berry** — Himp acquires one after a successful forage when at least two patch berries remain and capacity allows it. At a real meeting-stump gathering, Himp shares one with the hungriest eligible present neighbor (hunger at least 30). A second packed berry can be carried and shared at a later meeting.
- **Clover sprig** — Pip acquires one extra clover after a successful graze when stock and capacity allow it. The offered `eat_clover_sprig` action is valid only for Pip carrying one while hunger is at least 45; arrival revalidates and consumes exactly one sprig.
- **Ridge stone** — Himp acquires one at the Rocky Ridge mine (`mine_work`) at most once per glade day during his daytime work window when he has an established neighbor bond and inventory capacity allows it. The offered `lay_ridge_stone` action is valid only for Himp carrying one during his daytime window when the Shared Path Project with a bonded partner has not yet completed or advanced today; arrival at the meeting stump revalidates, consumes one stone, advances the Shared Path Project stage and visuals, and strengthens the partner bond.

New saves store `resident_inventory` as resident/item IDs and integer counts. Loads ignore unknown, malformed, or over-capacity entries. Older saves migrate `has_pocket_berry` and `has_pocket_clover_sprig` booleans to one-item stacks.

## GNOME-97 boundary

GNOME-17 defined the first two food items, and GNOME-97 added `ridge_stone` (`resources/items/ridge_stone.tres`) and its simulation-validated acquisition (`mine_work`) and downstream use (`lay_ridge_stone`). Registering an item or passing it in inference context alone does not authorize use; `world.gd` validates schedule, hunger, relationship bond, route, daily idempotency, and inventory capacity on both offer and arrival.

## Slot icons (2026-12-01, overnight run)

Each inventory slot in the resident panel has an `Icon` TextureRect that shows the item's own 16 x 16 sprite (`UniqueArt.item_texture`, the default look of `art/items/<item_id>/`) at 1:1, centred in the 32 px square (`STRETCH_KEEP_CENTERED`, nearest filtering: never enlarged). With art the label only shows the count when above one ("×3", bottom); without art it keeps the old three-letter name and count. `inventory_slot_entries` now includes the item `id`. Test: `resident_inventory_smoke`.
