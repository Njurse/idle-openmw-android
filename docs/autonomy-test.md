# Autonomy test: watch the character act on its own

A bare-bones way to *see* the idle behaviour on desktop, in the isometric view, under a
chosen risk stance.

```bash
bash tools/dev/desktop/autonomy-test.sh --stance cautious   # or normal | bold
```

It launches the engine into the world, then uses the dev command channel to switch on
`camera iso`, `roam on`, the stance, and a heartbeat, and follows the mod's log lines.
Change stance while it runs: `echo "stance bold" > mods/idle_openmw/dev_command.txt`.

## Where each piece lives

| Piece | File |
| --- | --- |
| Iso preset (45 deg heading, 45 deg downward tilt, positive pitch, distance 650, static camera via isoFollow.lua) | `scripts/idle/camera.lua` (`ISO_PRESET`, `applyPreset`) |
| Stance presets (flee / engage / retreat thresholds) | `scripts/idle/stance.lua` |
| Dev verbs `camera`, `stance`, `roam` | `scripts/idle/devVerbs.lua` |
| Verb parsing | `scripts/idle/uiReport.lua` (`parseCommand`) |
| Dispatch only | `scripts/idleDirector.lua` |

`idleDirector.lua` is already large, so new behaviour goes in small modules like these and
the director only calls them.

## Stances

| | flee at health | flee at danger | engage below danger | guardian retreat |
| --- | --- | --- | --- | --- |
| cautious | 50% | 0.45 | 0.15 | 60% |
| normal (= defaults) | 20% | 0.70 | 0.35 | 35% |
| bold | 10% | 0.90 | 0.55 | 20% |

Specs: `tests/spec/stance_spec.lua`, `devVerbs_spec.lua`, `camera_spec.lua`.

## Not yet judged

The headless suite proves the numbers and the verbs. The pixels (angle, distance, how the
view reads in a portrait window) and a live flee need a person at the real engine.
