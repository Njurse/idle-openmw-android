-- scripts/idle/camera.lua
-- Pure plan for an *isometric* camera lock.
--
-- WHY THIS IS PURE LUA, NOT A C++ PATCH
-- ------------------------------------
-- The original plan filed "isometric camera" under "needs OpenMW C++ work"
-- (docs/plan-reconciliation.md phase 2), on the assumption that the camera was
-- out of reach. It is not: `openmw.camera` is one of the packages handed to a
-- PLAYER script (apps/openmw/mwlua/luabindings.cpp:73), and it exposes exactly
-- the controls an isometric lock needs
-- (apps/openmw/mwlua/camerabindings.cpp:28):
--
--   camera.MODE            Static/FirstPerson/ThirdPerson/Vanity/Preview
--   camera.setMode(mode)   switch view
--   camera.setPitch(rad)   lock the vertical angle   (forced -> sticky)
--   camera.setYaw(rad)     lock the horizontal angle (forced -> sticky)
--   camera.setPreferredThirdPersonDistance(u)
--
-- "Forced" matters: `Camera::setPitch(angle, force)` sets `mLockPitch` when
-- forced (mwrender/camera.cpp:320), so one forced set latches the angle and the
-- game's own look controls stop moving it -- a *lock*, which is what an idle
-- game wants. A third-person camera at a fixed, steep pitch and a long distance
-- is the classic isometric read.
--
-- This module only computes the *plan*; scripts/idleDirector.lua applies it
-- through `openmw.camera`. Keeping the numbers here means they are unit-tested
-- and tunable from config without an engine.
--
-- WHAT THIS DELIBERATELY DOES NOT DO (the honest limit)
-- ----------------------------------------------------
-- It cannot hide the world's roofs and ceilings. An overhead view of Morrowind
-- looks through building interiors and under doorframes, and "backface culling"
-- does not fix that -- the occluders are fronts, not backs, and OpenMW already
-- culls back faces (components/sceneutil/mwshadowtechnique.cpp:1681). Hiding
-- them from an overhead camera is rendering-layer work in the engine, not a
-- data or Lua change. See docs/isometric.md.

local isoFraming = require('scripts.idle.isoFraming')

local M = {}

M.RAD = math.pi / 180

--: 35 degrees DOWN: the classic 2:1 isometric tilt, and steep enough to read the
--: ground while still showing the character's back.
--: SIGN: `camera.setPitch(v)` binds to `Camera::setPitch(-v, true)`
--: (mwlua/camerabindings.cpp:55), so in Lua POSITIVE pitch looks DOWN and negative looks up.
M.DEFAULT_PITCH = 35 * M.RAD
M.DEFAULT_DISTANCE = 640

--: The "Diablo" preset: a fixed 45-degree heading (so the view does not swing as the
--: character turns), a steep 45 degree downward tilt (positive pitch), and a slightly closer distance (650) than
--: classic Diablo so the character stays framed in a portrait window. A steeper,
--: closer Diablo-style view; tunable at runtime with `camera pitch|distance`.
--: mode = 'static': third-person mode shortens the camera at the first obstacle (see
--: scripts/idle/isoFollow.lua), so the preset places the camera itself.
M.ISO_PRESET = { isometric = true, mode = 'static', pitch = 45 * M.RAD, yaw = 45 * M.RAD, distance = 650 }

--: Inside a building the static iso camera looks through the roof and walls (docs/isometric.md,
--: "Interiors"). THIRD-PERSON mode does its own sphere cast from the character and stops at the
--: first obstacle (mwrender/camera.cpp:196-208), so a low, close, heading-following camera
--: always sits INSIDE the room. That is the cell-based fallback: pure Lua, no engine patch.
M.INTERIOR_PLAN = { mode = 'third', pitch = 28 * M.RAD, distance = 320 }

--: Cutaway defaults: hide geometry more than 180 units above the player's origin (a head is ~128;
--: Morrowind ceilings are 250+) within 1500 units of them.
M.CUTAWAY_HEIGHT = 180
M.CUTAWAY_RADIUS = 1500

M.MIN_DISTANCE = 64
M.MAX_DISTANCE = 8192

local function num(value, fallback)
  if type(value) == 'number' then return value end
  return fallback
end

--- Copy the isometric preset into a camera config section (mutates and returns it).
function M.applyPreset(cam)
  for key, value in pairs(M.ISO_PRESET) do cam[key] = value end
  -- the preset is framed by the viewport (scripts/idle/isoFraming.lua), not by the fixed distance
  cam.framing = cam.framing or {}
  cam.framing.enabled = true
  cam.distanceExplicit = false
  return cam
end

--- Decide whether -- and how -- to lock the camera this tick.
--- @param input {
---   cfg?    table,   -- the live config's `camera` section
---   phase?  string,  -- scripts/idle/lifecycle.lua phase id
---   manual? boolean, -- is the human driving?
---   viewport? table, -- { width, height } of the game view (ui.screenSize); nil = 16:9
---   fov?    number,  -- vertical field of view, radians (camera.getFieldOfView); nil = 60 deg
---   interior? boolean, -- the player's cell is an interior (cell.isExterior == false)
---   cutawayAvailable? boolean, -- the engine has camera.setCutaway (fork patch 0005)
--- }
--- @return { apply = boolean, reason? = string, pitch?, distance?, yaw? }
function M.plan(input)
  input = input or {}
  local cfg = input.cfg or {}

  if cfg.isometric ~= true then
    return { apply = false, reason = 'isometric camera is off' }
  end
  -- Never touch the camera outside the world: character creation and the load
  -- screen drive the camera themselves and a forced pitch would derail them.
  if input.phase ~= 'world' then
    return { apply = false, reason = 'not in the world yet' }
  end
  -- In manual play the human owns the camera; we must not fight their look.
  if input.manual and cfg.inManual ~= true then
    return { apply = false, reason = 'manual play owns the camera' }
  end

  -- Interiors: roofs and walls hide the character from a high static camera, so hand over to a
  -- third-person camera (it stops at the first wall). Config: camera.interior = { mode, pitch,
  -- distance, enabled = false to opt out }.
  local interiorCfg = type(cfg.interior) == 'table' and cfg.interior or {}
  -- With the engine's cutaway (roofs and ceilings hidden around the player) the static iso view
  -- works indoors too, so the third-person fallback is only for engines without it
  -- (camera.interior.useIso = false forces the fallback anyway).
  local cutCfg = type(cfg.cutaway) == 'table' and cfg.cutaway or {}
  local cutawayOk = input.cutawayAvailable == true and cutCfg.enabled ~= false
  local isoIndoors = cutawayOk and interiorCfg.useIso ~= false
  if input.interior == true and interiorCfg.enabled ~= false and not isoIndoors then
    local pitch = num(interiorCfg.pitch, M.INTERIOR_PLAN.pitch)
    local distance = num(interiorCfg.distance, M.INTERIOR_PLAN.distance)
    distance = math.max(M.MIN_DISTANCE, math.min(M.MAX_DISTANCE, distance))
    return { apply = true, mode = 'third', pitch = pitch, distance = distance,
      yaw = num(interiorCfg.yaw, nil), place = 'interior' }
  end

  local pitch = num(cfg.pitch, M.DEFAULT_PITCH)
  local distance = num(cfg.distance, M.DEFAULT_DISTANCE)
  if distance < M.MIN_DISTANCE then distance = M.MIN_DISTANCE end
  if distance > M.MAX_DISTANCE then distance = M.MAX_DISTANCE end

  local plan = { apply = true, pitch = pitch, distance = distance,
    mode = cfg.mode == 'static' and 'static' or 'third' }
  if plan.mode == 'static' then
    plan.smoothing = num(cfg.smoothing, 0.15)
    plan.height = num(cfg.height, nil)
    -- a static camera has no character heading to follow, so it needs SOME yaw
    plan.yaw = num(cfg.yaw, 45 * M.RAD)
    plan.place = input.interior == true and 'interior' or 'exterior'
    -- Cut the roof away indoors (and outdoors only when asked: an exterior building has no interior mesh).
    if cutawayOk and (input.interior == true or cutCfg.exterior == true) then
      plan.cutaway = { height = num(cutCfg.height, M.CUTAWAY_HEIGHT), radius = num(cutCfg.radius, M.CUTAWAY_RADIUS) }
    end
    -- Framing: distance + a screen-space look-at shift from the viewport, unless the caller
    -- pinned an explicit distance (`camera distance <u>`) or turned framing off.
    local framing = type(cfg.framing) == 'table' and cfg.framing or nil
    if framing and framing.enabled ~= false and cfg.distanceExplicit ~= true then
      local frame = isoFraming.frame({
        viewport = input.viewport, fov = input.fov, pitch = pitch, yaw = plan.yaw,
        fraction = framing.fraction, anchor = framing.anchor,
      })
      plan.distance = math.max(M.MIN_DISTANCE, math.min(M.MAX_DISTANCE, frame.distance))
      plan.lookOffset = frame.offset
      plan.framed = frame
    end
  end
  -- Optional fully-fixed orientation. Left nil by default so the camera keeps
  -- following the character's heading; set camera.yaw (radians) for a heading-
  -- independent lock.
  if type(cfg.yaw) == 'number' then plan.yaw = cfg.yaw end
  return plan
end

return M
