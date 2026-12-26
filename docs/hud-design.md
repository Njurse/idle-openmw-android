# HUD design (Android app)

The portrait HUD that wraps the engine. Read this before building the inventory, journal or map
screens so they match. The wider spec is [app-ui.md](app-ui.md); this file records what was built.
Code: `tools/android/apk/src/is/xyz/idle_openmw/`.

## Screen stack, top to bottom

| View | Role |
|---|---|
| `ViewportFrame` | The engine surface, with the PLATE frame, vignette and crest (`ViewportTrim`) drawn over it. |
| `StatStrip` | Three `PoolMeter`s (Health, Magicka, Fatigue), then gold and level. |
| `IntentCard` | "Doing now": the director goal and its reason, in plain words. |
| `OrderDock` | 3x4 grid of `OrderTile`s. Each tile is a verb with a `Glyphs` line icon. |
| `PortraitCard` | Full-length figure (`Wanderer`, until the engine sends a face), name, condition word. |
| `ActivityTicker` | WELL strip with the last log line. |
| `DebugDrawer` | Collapsed by default; raw state for testing. |

The root is built in `AppUi`. Papyrus is the ground behind everything.

## Visual language

- `Ornament.Frame` has three weights: **PLATE** (big panels: viewport, order panel), **TILE**
  (buttons, cards) and **WELL** (inset readouts: ticker, drawer, footers).
- PLATE is a bevelled gilt bar with a boss on each corner. TILE is one thin `GILT` line and a bevel;
  its studs and bright gold appear only while it is active, selected or pressed. WELL has no ornament.
- **Gold is rationed**: `GOLD_BRIGHT` means "now". A resting control never uses it for trim.
- Every big panel opens with a `TitleBar` (centred small capitals between engraved rails).
- Why these rules: [hud-critique.md](hud-critique.md).
- `Palette`: `EBONY` / `EBONY_DEEP` fills, `GOLD` / `GOLD_BRIGHT` trim, `GOLD_DIM` hairlines,
  `AMBER` for caution, `TAN` / `PARCHMENT` / `DISABLED` text, `INK` for text on papyrus, and the
  Morrowind pool colours `HEALTH` / `MAGIC` / `FATIGUE`. The Morrowind values mirror
  `scripts/idle/theme.lua` and [theme.md](theme.md); change them together.
- Type: serif. Labels are small spaced capitals. Values are plain serif in `PARCHMENT`.
- Tile states: **rest**, **pressed** (brighter, on touch-down) and **active** (gold-lit, the order
  being carried out now, crossed by a slow sheen).
- Motion: every button calls `HudKit.sink` (press); looping animators run only while their view is
  visible, and invalidate only that view. Allocate nothing in `onDraw`; `Glyphs` caches its paths.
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

## Layout: the top third, the lower two thirds

`AppUi.VIEWPORT_SHARE` hands the game the TOP THIRD of the screen (0.43 of the weighted height, because
the stat strip, ticker and debug line take their own height first; measured 33% on 1080x2400). Everything
below is HUD: stat strip, then ONE of these in the same slot, then the ticker.

- the **orders panel** (Doing now + the twelve tiles + portrait),
- the **inventory** (`InventoryPanel`),
- the **conversation** (`ConversationPanel` + a second `PortraitCard`), whenever the engine's Dialogue window is open.

## The conversation view

Appears by itself when the payload says `conversation.active` (scripts/idle/conversation.lua); the app
announces it with `{"command":"converse"}` so the mod holds the Dialogue window open (the 8 s auto-close in
`dialogueGuard` is suspended until Goodbye or 60 s with no taps). Back is Goodbye.

- **header**: the NPC's name in the `TitleBar`, as in the game.
- **scroll** (`Ornament.SCROLL`): papyrus fill, dark ink, the NPC's current line (read from the engine's own
  dialogue records via the `DialogueResponse` infoId). A tapped-but-unanswered topic shows as "You ask about ...".
- **services**: gold tiles (Barter, Repair, Travel...) from `servicesOffered`; a tap sends them as a topic.
- **topics**: blue links (112,126,207) on an ebony well, heard ones dimmer and first. A tap sends
  `{"command":"topic","topic":"..."}`; **Goodbye** sends `{"command":"goodbye"}`.
- **honesty**: `conversation.wired` is false unless the engine carries patch 0007 (see
  [dialogue.md](dialogue.md)); the view then shows "preview: topics not wired" beside TOPICS.

## Morrowind look pass (all drawn in code, no resources)

`Ornament.Frame` has a raised bevel on tiles (light top/left, dark bottom/right) and a `SCROLL` weight
(grained papyrus, ink trim, scorched rim from `Vignette`). `Divider` is the
section rule (a fading hairline with a diamond). Order tiles keep their press and active tints.

## Previewing the conversation without an engine

`am start -n is.xyz.idle_openmw/.AppActivity --ez talk true [--ez wired true]` opens a canned conversation
with Arrille (`PreviewEngine`); the Talk tile does the same from the UI. `wired true` mimics patch 0007, so
topics answer and move to the "heard" state. `--ef health 0.18` shows the critical look.
