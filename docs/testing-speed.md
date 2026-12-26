# Running tests at an accelerated simulation speed

Testing only. `speed <n>` in `mods/idle_openmw/dev_command.txt` (clamped 0.1..10,
`scripts/idle/simSpeed.lua`). The player script cannot call `openmw.world`, so it sends the global event
`IdleOpenMW_Speed` and `scripts/idleWarden.lua` calls `world.setSimulationTimeScale`
(`worldbindings.cpp:87`, applied from the engine's action queue). Never persisted: the engine resets the
scale to 1 on every new game / load (`datetimemanager.cpp:61`). `speed ?` (any non-number) logs the
applied scale and the simulation time. NOTE: the warden's own `dev_command.txt` polling does not work
(it never fired in a live run); only events from the player script reach it.

## Measured (live, F:/OpenMW-build-cutaway, Pelagiad)

`tools/dev/desktop/speed-test4.sh`: `heartbeat 5` accumulates Lua's `dt`, so its real-time interval is
5/scale if `dt` is scaled.

| scale | median real interval | expected |
|---|---|---|
| 1 | 5.00 s | 5.00 |
| 2 | 2.50 s | 2.50 |
| 4 | 1.20 s | 1.25 |
| 8 | 0.60 s | 0.62 |
| 10 | 0.50 s | 0.50 |

**`dt` handed to Lua is simulation time and scales exactly.** The frame rate stays ~60 fps, so each
frame carries `scale/60` s.

## Timer audit

- Director/executor timers (`goalCommit`, `chaseCap`, `survivalState`, stuck timers, `pathRetry`,
  `dialogueGuard`) use the director's own `self.time` (summed `dt`) or `core.getSimulationTime()`:
  **simulation time, so they scale together**. A 5 s stuck timer is still 5 *game* seconds.
- Frame-counted loops (`everyFrames`: dev command poll, API poll, telemetry; the exit loop's
  `EXIT_MAX_FRAMES`) run on **real frames**, not game seconds: the poll rate does not speed up, and
  the exit loop's 2700-frame budget is 45 real seconds whatever the scale.
- Nothing in `idle/` reads `os.time`/`os.clock`; wall-clock is used only for offline progress
  (`runtime/engine.lua`), unaffected by the scale.
- Risk at high scale is not timers but per-frame displacement: at 10x each frame advances 1/6 s, so
  combat reactions (one tick = 2 simulation s = 0.2 real s) and physics get coarser.

## What held, what did not

- Leaving the Pelagiad tavern (`act go_out`): succeeded in 2.5-3.5 real s at 1x, 2x, 4x, 8x and 10x.
- A fight at 10x ended with the character DEAD (the director stayed in "Holding: Dead", world paused).
  One sample, so not proof that 10x breaks combat; but survival decisions get 10x fewer frames per
  game second, so treat combat checks above ~4x as unreliable.
- sim/real ratios measured inside the tavern are NOT trustworthy: the idle brain walks up to the quest
  NPC, opens Dialogue (which pauses the world), the guard closes it, and it repeats every ~15 s, so
  simulation time advances far slower than real time. That loop is a real bug worth fixing.

Recommendation: up to 4x for long walks/roaming checks; confirm anything involving fights or survival at 1x.
