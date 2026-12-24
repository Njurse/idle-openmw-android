# Character progression

The character grows the way Morrowind counts it, rebuilt in pure Lua because OpenMW's Lua API does not expose the engine's counters.

- **Skill increases** are detected by diffing skill bases between snapshots (`scripts/idle/progression.lua`), so natural use and simulated training both count. Only class major/minor skills count toward the level; every skill feeds its governing attribute's multiplier.
- **Training** (`train` goal, executor `train` command) now rolls a full progress bar into `base + 1` (`scripts/runtime/growth.lua`). Before, progress was capped at 1 and the skill never rose.
- **Level-up**: after `behaviour.skillIncreasesPerLevel` (10) counted increases the `rest` goal gets a floor on its need, and the rest batch ends with a `levelUp` command: three attributes raised by x1..x5 (by increases per attribute), best-fed first, then class-favoured, then lowest. The executor writes the attributes and bumps the level. Gated by `behaviour.simulateActions`.
- If a level-up does not land, the director waits 600 sim seconds before asking to sleep again.
- Counters persist in the director save (`progress`). Bases are re-baselined on load, so no double counting.

**Not yet checked in the game:** that scripts may write `types.NPC.stats.skills.<id>.base`, `attributes.<id>.base` and `types.Actor.stats.level.current` from the player script (writes are SelfObject-only), and what `level.progress` really reports (statCrunch still clamps it to 0..1, but the director no longer uses it).

## Gear

- `scripts/idle/gear.lua` scores carried weapons (best listed hit x skill with that weapon type) and armor (base armor rating; value as a fallback) and plans one equip per slot when a carried item beats the worn one by 10%. Bows, crossbows, thrown weapons and ammo are left alone for now.
- The `gear` goal (need 0.7 while a plan exists) sends `equip` commands; after sending, the director waits 300 sim seconds before trying again so a refused item cannot loop.
- `Executor:equip` now passes the WHOLE outfit (current equipment plus the one change) to `setEquipment`; passing a single slot may unequip everything else. Combat prefers the weapon in hand over "dearest in the pack".
- Not yet checked in the game: `getEquipment` answering slot -> object, and `setEquipment` semantics for unlisted slots; the observer reads `chopMaxDamage/slashMaxDamage/thrustMaxDamage` and `baseArmor` from the records.

## Quests

The mod cannot drive dialogue (docs/limitations.md 1.2), so it does not "do" quests; it notices them.

- `scripts/idle/questLog.lua` compares the journal's quests between snapshots (`snapshot.player.quests`) and reports started, advanced and finished quests. The first snapshot is a baseline, and an empty read after a non-empty one is treated as a failed read.
- The director logs each change, queues a notification (`Director:drainNotifications`, printed as `idle-openmw: notify [...]` for now), and persists the stages in its save.
- A quest that just moved raises the `quest` goal's need for 5 minutes (the next lead is usually close).
- If no quest has moved for 30 sim minutes, the player gets one "no quest progress" notification, since that is when guidance helps. It repeats only after something moves again.
- Not done: choosing quest destinations. That needs a stage -> place table, which I did not invent from memory; it would need to be built from the game data.

### What the player puts on stays on

`gear.observePins` compares the worn outfit between snapshots. A slot that changes without the picker having asked for it (the console's inventory, or the game's own window) is **pinned**, as is a slot the player empties. Pinned slots are skipped by `gear.plan`, logged as "Keeping your choice in <slot>", and saved with the director. The first snapshot is only a baseline, so the starting outfit is still the picker's to improve. `gear.unpin(pins, slot)` hands a slot back; the inventory UI will need a button for it. Known gap: if combat has to draw a weapon from the pack because nothing is in hand, that equip reads as the player's choice and pins the weapon slot.

## Verified live (probe, 2026-12-24)

- Skill base, attribute base and `level.current` writes work from `openmw.self`; the `self.object` form throws "Allowed only in local scripts for 'openmw.self'".
- `getEquipment` answers slot -> item; `setEquipment` works with `openmw.self` and fails with `self.object` (so `Executor:equip` now uses `self`).
- Weapon and armor records report damage (steel longsword 20) and base armor (steel cuirass 15).
