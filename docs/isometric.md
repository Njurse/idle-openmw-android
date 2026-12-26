# The isometric perspective

An idle game reads best from a fixed, overhead angle: you watch the character
work, not through their eyes. This is how far that can be taken in this mod, and
where the wall is.

> **Note (2026-12-26):** this page describes the first, third-person pitch lock. Since then the camera gained a `static` mode (the `Diablo` preset in `scripts/idle/camera.lua`: fixed 45 degree yaw and pitch, camera placed by `scripts/idle/isoFollow.lua` and `isoFraming.lua`) and a roof cutaway (`camera.setCutaway`, engine patch `0008-camera-cutaway.patch`). Read those files for current behaviour; `camera.isometric` still defaults to false until the new view is checked in the game.

## It is a runtime feature, not an engine patch

The original plan filed the isometric camera under "needs OpenMW C++ work"
(`docs/plan-reconciliation.md`, phase 2, on the strength of the *OpenNevermind*
mod). That was wrong. `openmw.camera` is one of the packages handed to a **PLAYER
script** (`apps/openmw/mwlua/luabindings.cpp:73`), and it exposes exactly what a
fixed camera needs (`apps/openmw/mwlua/camerabindings.cpp`):

```lua
local camera = require('openmw.camera')
camera.setMode(camera.MODE.ThirdPerson)
camera.setPitch(0.6109)                   -- ~ 35 degrees DOWN (positive = down), forced
camera.setPreferredThirdPersonDistance(640)
```

The key detail is that `setPitch`/`setYaw` are **forced**: the engine's
`Camera::setPitch(angle, force)` sets `mLockPitch` when forced
(`apps/openmw/mwrender/camera.cpp:320`), so one call *latches* the angle and the
game's own look controls stop moving it. That is the "lock".

## Where the numbers live

- `scripts/idle/camera.lua` — **pure**: decides *whether* to lock and with what
  pitch/distance, clamped to a sane range. Unit-tested (`tests/spec/camera_spec.lua`).
- `scripts/idleDirector.lua` — the applying half: calls `openmw.camera` when the
  plan says to. A no-op outside the world, so it never fights character creation.

Config (`scripts/idle/config.lua`, `camera`):

| Key | Default | Meaning |
| --- | --- | --- |
| `isometric` | `false` | master switch — **off by default** |
| `pitch` | `0.6109` | radians; ~ 35° down (positive looks down), the classic 2:1 iso tilt |
| `distance` | `640` | third-person distance, engine units |

## It is verified on the built engine

The lock was a claim until it was measured on the forked 0.52 engine. It is now:

```
dev_command.txt: "camera on"        # turns the lock on at runtime
-> idle-openmw: camera isometric=true pitch=0.6109 distance=640
bridge "ui" before: camera = { mode = 3, pitch = 0,       yaw = 0.84, distance = 192 }
bridge "ui" after : camera = { mode = 3, pitch = 0.6109,  yaw = 1.18, distance = 192 }
```

`pitch` lands on the configured value exactly, which is the lock: `camera.setPitch(v)`
binds to `Camera::setPitch(-v, true)` — the `true` is `force`, so it latches `mLockPitch`
and the game's own look controls stop moving it (`camerabindings.cpp:55`,
`mwrender/camera.cpp:320`). The dev channel verbs are `camera on|off`,
`camera pitch <radians>`, `camera distance <units>`; the applied state is readable from
the bridge's `ui.camera`, because an isometric lock is otherwise invisible from outside.
| `yaw` | `nil` | a fully-fixed heading in radians; `nil` = follow the actor |
| `inManual` | `false` | keep the lock even while the human is driving |

It is **off by default on purpose**: a forced camera angle is not something to
spring on a first run, and the exact angle is a taste that wants a real screen to
judge. Turn it on from the console's **Setup** tab (`Isometric camera`) to try it.

**Correction:** the earlier note that `pitch` "lands on the configured value exactly" only proved the
number, not the direction. A screenshot at -0.785 looked UP at the sky: Lua `setPitch(v)` binds to
`Camera::setPitch(-v, true)` (`mwlua/camerabindings.cpp:55`), so **positive pitch looks down**. The
preset is now +35 / +45 degrees.

**Static mode (the preset).** ThirdPerson shortens the camera at the first obstacle
(`mwrender/camera.cpp:196-208`, a sphere cast), so distances of 650, 1200 and 2500 all rendered the
same close view. The preset therefore uses `mode = 'static'`: `scripts/idle/isoFollow.lua` places the
camera at `target - forward(yaw,pitch) * distance` every frame (`setStaticPosition`, with smoothing
`camera.smoothing`, default 0.15) and forces `setPitch`/`setYaw`. Static mode returns before the
obstacle cast (`camera.cpp:164-166`). Judged on screen in Seyda Neen at pitch 45 deg, yaw 45 deg,
distance 650: the character is about 100 px tall in 1600x900, centred, seen from a high diagonal.
`camera third` returns to the third-person plan. Limit: in interiors, roofs and walls sit between the
camera and the character.

Not yet judged on a screen elsewhere: the distance is arithmetic and
tested, but the pixels are not — same caveat as the layout overrides in
`docs/ui-overhaul.md`.

## The honest limit: it cannot hide the roofs

An overhead view of Morrowind looks **through building interiors and under
doorframes**: the camera sees the ceiling/roof of the cell the character is in,
and the walls of the ones around it. The note it answers ("backface cull the
landscape/buildings?") does not fix this, and it is worth saying why:

- OpenMW **already culls back faces** — the shadow pass is the only place that
  deliberately flips to front-face culling (`components/sceneutil/mwshadowtechnique.cpp:1681`);
  the visible pass culls back faces as normal.
- The occluders in an overhead view are **front** faces: a roof's outer surface,
  a wall's near side. Culling them would punch holes in the world, not reveal it.

What actually solves it is an engine feature — a "cutaway" mode that hides
scene-graph nodes above a height threshold, or per-cell "no roof" flags — which
is C++ rendering work in the port, not data and not Lua. That belongs in the
port's patch layer (`buildscripts/patches/openmw/`) alongside the orientation and
inset changes named in `docs/android.md` §"The good news".

So today: the isometric *angle* is a Lua toggle, and the roof problem is a known,
named piece of engine work, not a mystery.

## Framing: size and placement follow the viewport

`scripts/idle/isoFraming.lua` (pure, `tests/spec/isoFraming_spec.lua`) replaces the hand-tuned
distance for the static iso preset. The Android shell draws the game into the **top third** of a
portrait phone (about 1080x780, aspect ~1.4:1; `docs/android.md`, "Still open here"), not the 16:9
desktop window the old 650-unit distance was judged in.

- OpenMW's field of view is **vertical** (`viewportToWorldVector` scales y by `tan(fov/2)` and x by
  `aspect * tan(fov/2)`, `mwlua/camerabindings.cpp`), so the viewport is `2 d tan(fov/2)` units tall at
  distance `d`. A 128-unit character at pitch `p` projects to `128 cos p + 40 sin p`; set that equal
  to `fraction * viewHeight` and solve for `d` (default `fraction = 0.14`, about 735 units at 45 deg / 60 deg
  FOV, close to the old 650). Aspect only matters through a floor: if less than 700 world units would be
  visible across, the camera backs off.
- `anchor` (default 0.08) aims the camera that fraction of the view height *above* the character along the
  camera's screen-up vector, so the character sits a little below centre (Diablo style).
- Inputs come from the engine: `ui.screenSize()` for the aspect and `camera.getFieldOfView()` for the FOV
  (`idleDirector.lua: cameraViewport/cameraFov`). `openmw.camera` has no viewport-size call, and
  `setFieldOfView` exists but is not used. Unknown values fall back to 16:9 / 60 degrees.
- Config: `camera.framing = { enabled, fraction, anchor }`. An explicit `camera distance <u>` pins the
  distance (`distanceExplicit`) and wins; `camera frame [fraction]` (dev verb) re-enables framing and sets the
  fraction. Third-person mode is unaffected (it has no look-at offset).

Not judged on a real screen: the numbers are arithmetic, and the character's apparent size depends on the race
and on the real game viewport. Retune `fraction` / `anchor` once the engine draws into the phone view.

## Interiors and roofs: what is possible

Lua surface that exists (`mwlua/camerabindings.cpp`): `camera.setMode/getMode`, `setPitch/setYaw` (forced),
`setStaticPosition`, `setPreferredThirdPersonDistance`, `setFocalPreferredOffset`, `setCollisionType`,
`get/setFieldOfView`, `get/setViewDistance`, `viewportToWorldVector`, `worldToViewportVector`. There is **no
`setNearClip`** and no way to hide nodes. `nearby.castRenderingRay` can tell us a building is between the camera
and the character, but nothing in Lua can then remove it.

**Implemented: cell-based fallback** (`camera.plan`, `input.interior` from the snapshot's
`player.cell.isExterior == false`). Exterior: static iso as above. Interior: a **third-person** plan with its
own pitch and distance (`camera.interior = { enabled, pitch = 28 deg, distance = 320 }`, heading follows the
character). Third person does the sphere cast that static mode skips (`mwrender/camera.cpp:196-208`), so the
camera stops at the first wall instead of sitting outside it. Switching back outdoors re-snaps the static
camera (`state.camPos` is cleared). `camera.interior.enabled = false` opts out.

**Not solved in Lua** (the exterior roof/wall case, and interiors seen from above):

1. A ray-based nudge (ray camera -> character, steepen pitch when a building is hit) only trades one problem for
   another: at 60+ degrees you see the roof instead of the wall. It was left out on purpose.
2. **Engine patch proposal: cutaway.** In the fork's patch layer (`buildscripts/patches/openmw/`), touch:
   - `apps/openmw/mwrender/renderingmanager.cpp` — a per-frame `cutaway(playerZ, radius)` pass that sets a node
     mask / `osg::StateSet` clip on static objects whose bounds' min z is above the player's head and within
     `radius` of the player (the roof is a separate NIF node in most buildings, the ceiling mesh in interiors);
   - `apps/openmw/mwrender/objects.cpp` / `components/sceneutil/` — a `NodeMask` bit (e.g. `Mask_Cutaway`) for
     those nodes so they can be culled without unloading them;
   - `apps/openmw/mwlua/camerabindings.cpp` — one binding, `camera.setCutaway(heightAboveActor, radius)`,
     (0 = off), so the Lua side stays the single decision-maker and this module only picks the numbers.
   Fade by alpha over ~0.3 s rather than popping. Cost: moderate C++ and a rebuild of the Android engine.

## Cutaway engine patch (0008-camera-cutaway.patch)

Implemented as proposed, but with a per-fragment discard instead of a node mask: Morrowind buildings are one
mesh, so no per-node mask can separate a roof from its walls. `camera.setCutaway(height, radius)` stores the values in
`RenderingManager`; each frame they reach the shared `cutaway` uniform (`SharedUniformStateUpdater`, world z =
player z + height, radius squared), and `files/shaders/compatibility/objects.frag` discards fragments above that z within
`radius` of the player (xy), using `osg_ViewMatrixInverse` and the existing `playerPos` uniform. Radius 0 is off and is the
default, so nothing changes until Lua calls it. `getCutaway()` returns `height, radius`. Terrain, sky and water are
untouched. The GLES single-object shaders (patch 0003, Android) are NOT patched yet.

Lua side: `camera.cutaway = { enabled, height = 180, radius = 1500, exterior = false }` and `camera.interior.useIso`.
When the binding exists, interiors keep the static iso view with the cutaway instead of the third-person fallback; the
director switches it off (`setCutaway(0, 0)`) whenever the plan has none. Dev verb: `camera cutaway on|off|<height> <radius>`.
Needs a live check: that ceilings vanish without holes in walls, and what the chosen height does to tall rooms.
