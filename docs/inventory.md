# Inventory screen (Android app)

The player dresses the character; the character keeps it on. This is the app's own screen, not the
engine's inventory window: it is drawn in `tools/android/apk/src/is/xyz/idle_openmw/` and opened by the
`Inventory` order tile. Visual rules: [hud-design.md](hud-design.md).

## What the player sees

`InventoryPanel` takes the order panel's place (the game is dimmed, not hidden). Top to bottom:

| Part | What it is |
|---|---|
| Header | "PACK", how many things are carried, **Close** (the back button closes it too) |
| Worn strip | One `GearTile` per slot: helmet, cuirass, right/left hand, greaves, boots, amulet, ring, then any other slot that is worn or hand-picked. Bare slots are dim. |
| Pack | 4-column grid of `GearTile`s, worn first, then wearable, then the rest |
| Detail | The selected item or slot: name, slot, damage/armor, weight, value, and the buttons |
| Footer | Weight carried / capacity, gold |

Marks on a tile: a **gold diamond** (top right) means worn; an **amber outline diamond** (top left) means
the player chose it, so the character will not swap that slot by themselves.

Buttons: **Put on** (an `equip` order), **Take off** (`unequip`), **Let them choose** (`unpin`, shown only
for a slot the player dressed by hand).

## The contract with the mod

All of it is in [`scripts/idle/appInventory.lua`](../mods/idle_openmw/scripts/idle/appInventory.lua)
(pure, specced in `tests/spec/appInventory_spec.lua`), reached through `appPayload.lua` (payload
version 2).

Mod to app, in every push, key `inventory`:

```json
{ "items": [ { "id": "chitin_cuirass", "name": "Chitin Cuirass", "kind": "armor", "count": 1,
               "slot": "Cuirass", "slotLabel": "Cuirass", "worn": true, "pinned": true, "canWear": true,
               "stat": 18, "statLabel": "armor", "weight": 12.0, "value": 120 } ],
  "pinned": ["Cuirass"], "total": 12 }
```

The list is capped at 60 (`MAX_ITEMS`); `total` says how many are carried. Worn items always make the cut.

App to mod, through `openmw.android.pollCommand()`:

```json
{ "command": "equip",   "payload": { "id": "iron_dagger" } }
{ "command": "unequip", "payload": { "slot": "Helmet" } }
{ "command": "unpin",   "payload": { "slot": "Helmet" } }
```

A bad payload (no id, an unknown slot) is refused with a reason in the activity log, never passed on.

## Why the character keeps what the player chose

`equip` and `unequip` go through `Executor:equip` / `Executor:unequip`
(`scripts/runtime/outfit.lua`). Neither is marked "by us", so the director's `gear.observePins` sees a
slot change it did not ask for and **pins** the slot; the gear picker skips pinned slots
([progression.md](progression.md)). `unpin` calls `Director:unpinSlot`, which also lets the picker look
at that slot straight away.

## Testing it without the engine

The UI-only build (`AppActivity`) runs `PreviewEngine`, a small stand-in for those rules: it answers the
same three commands and pushes a fresh report through the real `Bridge` path. So on the emulator a tap
on "Put on" really changes the screen. `bash tools/android/tests/ui-loop.sh --avd Medium_Phone`.

## Not done yet

- Real item icons (the glyphs are line drawings by kind and slot).
- Filters or search once a pack is long (the cap keeps it to 60 rows).
- Dropping, selling and using potions from this screen.
- Ammunition, rings in the right-hand slot (the engine slot map only knows the left ring).
- Not run against the live engine: that needs the arm64 phone.
