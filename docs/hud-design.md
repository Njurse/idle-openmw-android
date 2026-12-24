# HUD design (Android app)

The portrait HUD that wraps the engine. Read this before building the inventory, journal or map
screens so they match. The wider spec is [app-ui.md](app-ui.md); this file records what was built.
Code: `tools/android/apk/src/is/xyz/idle_openmw/`.

## Screen stack, top to bottom

| View | Role |
|---|---|
| `ViewportFrame` | The engine surface, inside a PLATE frame. Never covers the panels below it. |
| `StatStrip` | Three `PoolMeter`s (Health, Magicka, Fatigue), then gold and level. |
| `IntentCard` | "Doing now": the director goal and its reason, in plain words. |
| `OrderDock` | 3x4 grid of `OrderTile`s. Each tile is a verb with a `Glyphs` line icon. |
| `PortraitCard` | Face window, name, level, condition word. |
| `ActivityTicker` | WELL strip with the last log line. |
| `DebugDrawer` | Collapsed by default; raw state for testing. |

The root is built in `AppUi`. Papyrus is the ground behind everything.

## Visual language

- `Ornament.Frame` has three weights: **PLATE** (big panels: viewport, order panel), **TILE**
  (buttons, cards) and **WELL** (inset readouts: ticker, drawer, footers).
- Each frame is an ebony fill, a gold outer line, a dim inner hairline, and diamond corner studs
  (PLATE largest, TILE small, WELL none).
- `Palette`: `EBONY` / `EBONY_DEEP` fills, `GOLD` / `GOLD_BRIGHT` trim, `GOLD_DIM` hairlines,
  `AMBER` for caution, `TAN` / `PARCHMENT` / `DISABLED` text, `INK` for text on papyrus, and the
  Morrowind pool colours `HEALTH` / `MAGIC` / `FATIGUE`. The Morrowind values mirror
  `scripts/idle/theme.lua` and [theme.md](theme.md); change them together.
- Type: serif. Labels are small spaced capitals. Values are plain serif in `PARCHMENT`.
- Tile states: **rest**, **pressed** (brighter, on touch-down) and **active** (gold-lit, the order
  being carried out now).
- No resources: everything is drawn in code (the APK build compiles no resource table).

## Rules

- Every control is a verb. The player directs; nothing steers the character directly.
- The active tile follows the director goal through `OrderDock.orderFor(goal)`. Unknown goals
  light nothing. Keep this table in step with the director's goal ids.
- Portrait condition thresholds are health <= 0.5 wounded, <= 0.25 critical. They match the
  director; change them in both places.
- Status bar: `AppUi` owns exactly one inset mechanism per API level (API 30+ a window-insets
  listener; 24-29 the platform insets the content). Do not add a second or the top double-insets.
- Shrink text to fit (`OrderTile`, `PortraitCard`) rather than ellipsising.

## Inventory and journal screens

Reuse, do not re-skin:

- A slide-over **PLATE** panel from the right or bottom, over a dimmed `ViewportFrame`.
- Items in a grid of **TILE** cells (`Ornament.Frame(TILE)`); draw item icons with the same
  stroke style as `Glyphs.draw(canvas, id, cx, cy, radius, paint)`, add ids there for new glyphs.
- A **WELL** footer for weight and gold, in the `StatStrip` text style.
- Build text with `HudKit.text/label`, sizes with `HudKit.dp`, plates with `HudKit.plate`.
- Selected cell uses the tile **active** look; a pressed cell uses **pressed**.
- The orders `inventory`, `journal`, `magic`, `map` already exist in `AppUi.COMMANDS` and are the
  entry points. The inventory is built: see [inventory.md](inventory.md) (`InventoryPanel`, `GearTile`).

## Bridge fields used

`Bridge.State`: `goal`, `reason` (from `goalReason`), `mode`, `caption` (the `cell` field),
pools (`health`, `magicka`, `fatigue`, 0..1), `goldAmount`, `level`, `playerName`, `lastLog`
(newest log message), plus `phase`/`screenKind` for chargen. See [bridge-api.md](bridge-api.md).

## Activity feed

The "what is happening / what just happened" lines come from `scripts/idle/feed.lua`, which watches
only the mod's own events: goal changes, health dropping below 50% and 25% (once per crossing, with
a `warn` / `bad` level) and each activity-log entry with its own level. Identical consecutive lines
are dropped; the ring keeps 6. It reaches the app as `feed` in the payload (`message`, `level`,
`time`); `ActivityTicker.setFeed` shows the newest three, the newest brightest, `warn` in amber and
`bad` in the health red. The Lua overlay shows the same three lines in its bottom box. There is no
file or outside channel: `narration.txt` was removed.

## Still missing

- A real portrait bitmap from the engine (`PortraitCard.setBitmap` exists; nothing feeds it).
- Stance switch (cautious / normal / bold).
- The `sneak` order: the mod refuses the command, so the tile does nothing useful yet.
- A "queued order" highlight, distinct from the active one.

## In-game Lua debug overlay (test only)

`scripts/debugOverlay.lua` (player script), text from `scripts/idle/debugHud.lua`, geometry from
`scripts/idle/debugLayout.lua`; the last two are pure and tested. It exists so desktop runs show what
the director is doing. It stands down under the Android shell, where the app is the HUD. Tap the
card to collapse it; tap anywhere else to `walk_to` that point ([tap-to-move.md](tap-to-move.md)).

## Taking screenshots

```bash
bash tools/android/tests/ui-loop.sh --avd Medium_Phone
```

The `idle_openmw` AVD has no system image, so use `Medium_Phone`. Flags `--no-build --no-boot`
just shoot the running build; `python tools/android/tests/read_screen.py <png>` reads one back as
numbers. Output lands in `build/device/` (see [android.md](android.md)).
