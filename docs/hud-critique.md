# HUD critique (2026-12-26)

The portrait HUD judged against Morrowind's own windows and against one-handed phone use. Ranked by
value. "Before" is `build/device/hud2-*.png`, "after" is `hud3-*.png`. The rules that came out of it
are in [hud-design.md](hud-design.md).

## 1. Gold meant nothing (fixed)

- **Wrong:** twelve resting tiles, two plates and the portrait all wore the same bright gold, double
  lines and four diamond studs. About sixty studs were on screen at once.
- **Why:** when everything is lit, the active order is not. Morrowind's buttons are plain; ornament
  sits on the window border.
- **Fix:** resting controls use worn `GILT` and one bevel. Studs and bright gold appear only on an
  active, selected or pressed control. Plates got the thick bevelled bar with corner bosses.

## 2. The portrait was a placeholder pill (fixed, stand-in)

- **Wrong:** a circle on a blob, stretched down a quarter of the panel. It was the largest object in
  the HUD and said nothing about who you follow.
- **Why:** this is a game about watching one person.
- **Fix:** `Wanderer`, a hooded full-length figure under Red Mountain and the two moons, like the
  full-body figure in Morrowind's inventory. It suits a tall window and shifts to amber and red with
  health. The real face still has to come from the engine.

## 3. Windows had no title bars (fixed)

- **Wrong:** panels opened with a 9sp label in the corner; each screen started differently.
- **Why:** the centred caption between two rails is the strongest "this is Morrowind" signal, and in
  dialogue the NPC's name IS the window title.
- **Fix:** `TitleBar` (small capitals, engraved rails) on Doing Now, the conversation and the Pack.
  It also replaces three stacked header rows in the conversation.

## 4. The empty gutters were the brightest thing on screen (fixed)

- **Wrong:** pale papyrus margins out-shone the game and every panel.
- **Why:** the eye goes to the brightest area. `app-ui.md` asks for deep amber / burnt sienna.
- **Fix:** `Papyrus.scorched`: darker sienna with a burnt rim. The setup screen keeps the pale page.

## 5. Small text failed contrast (fixed)

- **Wrong:** the MAGICKA label in the pure pool blue was about 2.3:1 on ebony and touched its own
  "61%". The oldest feed line was about as faint.
- **Fix:** labels use lighter tints and the bars keep the true colours. Feed ages fade less, body
  text went up 1sp, the purse column shrank, and gold and level now share a right edge.

## 6. Text was cut mid-line (fixed)

- **Wrong:** an NPC's reply lost its last word with no sign there was more; the topic list and pack
  grid sliced through rows. More than four services would have run off the panel.
- **Fix:** scrolling areas fade at the cut edge, a new reply starts at the top, and services wrap
  three to a row.

## 7. Touch targets were small (fixed)

- **Wrong:** Close was about 27dp high, services 34dp, topics 35dp, Goodbye 40dp. Plate buttons gave
  no press feedback at all.
- **Fix:** 38 to 44dp, full-width rows, and every button now sinks and springs back. 48dp would be
  better, but costs a visible topic or pack row.

## 8. Nothing moved (fixed)

- **Wrong:** a watched, idle game with a still HUD looks stalled.
- **Fix:** a gold sheen crosses the active tile every 2.5 s; a given order flashes and ticks; a new
  feed line arrives on a gold flash; a pool under 25% throbs; a change of goal fades in.

## 9. The game window's frame was broken (fixed)

- **Wrong:** the game view covered half of each corner stud, and the picture ended in a hard edge.
- **Fix:** the frame is drawn over the game (`ViewportTrim`), with an edge vignette, a centred place
  name and a Moon-and-Star crest.

## 10. The game view resized as the feed filled (fixed)

- **Wrong:** the ticker grew from one line to three, shrinking the viewport each time.
- **Why:** on a phone that resizes the engine's surface, not just a box.
- **Fix:** three rows are always reserved.

## Still open

- **Pack height:** only about a row and a half of items show. The worn strip repeats what the grid
  already lists first, and gold appears twice. Merging them needs a design decision.
- **Sneak** looks like a working order, but `hud-design.md` lists it as refused by the mod.
- **Four tiles open screens** (Inventory, Journal, Magic, Map) and eight give orders, yet they look
  the same. Splitting them needs new order-dock grouping.
- **The typeface** is the platform serif. A real Magic Cards look needs a bundled, licensed font.
- **The debug line** still takes a row. Hide it in release builds.
- **Not tested on the phone:** the overlay over the live engine surface, and animation cost. On the
  emulator the sheen's frames took 32 ms at the median, which says little about real hardware.
