-- scripts/idle/isoFollow.lua
-- Where to put a STATIC camera so it looks down at a target from a fixed diagonal.
--
-- WHY STATIC MODE: ThirdPerson shortens the camera with a sphere cast from the character to
-- the wanted position and stops at the first hit (mwrender/camera.cpp:196-208), so a preferred
-- distance of 650, 1200 and 2500 all rendered the same close view. Static mode returns before
-- that block (camera.cpp:164-166) and places the camera wherever `setStaticPosition` says
-- (mwlua/camerabindings.cpp:54); the cost is that WE must follow the character.
--
-- CONVENTIONS (verified against the engine, then against a screenshot):
--   * Lua `setYaw(v)` / `setPitch(v)` bind to the engine's `-v` (camerabindings.cpp:55,61), so
--     Lua yaw 0 faces +Y (north), Lua yaw grows clockwise toward +X, and POSITIVE pitch looks
--     DOWN. The view direction is forward = (sin(yaw)*cos(pitch), cos(yaw)*cos(pitch), -sin(pitch)).
--   * The camera therefore sits at  target - forward * distance.
--
-- PURE: plain tables in, plain tables out. No openmw.* here.

local M = {}

M.DEFAULT_HEIGHT = 60   -- aim at the chest, not the feet (units above the actor's origin)
M.DEFAULT_SMOOTHING = 0.15

--- Unit view direction for a Lua yaw/pitch (radians).
function M.forward(yaw, pitch)
  local c = math.cos(pitch)
  return { x = math.sin(yaw) * c, y = math.cos(yaw) * c, z = -math.sin(pitch) }
end

--- Camera position that looks at `target` from `distance` away.
--- @param target {x,y,z}
--- @param height? number added to target.z (the look-at point)
--- @param offset? {x,y,z} added to the look-at point too (scripts/idle/isoFraming.lua: a
---   screen-space shift so the character sits below the middle of a short, wide viewport)
function M.position(target, yaw, pitch, distance, height, offset)
  local f = M.forward(yaw, pitch)
  local h = height == nil and M.DEFAULT_HEIGHT or height
  local o = offset or { x = 0, y = 0, z = 0 }
  return {
    x = target.x + o.x - f.x * distance,
    y = target.y + o.y - f.y * distance,
    z = target.z + h + o.z - f.z * distance,
  }
end

--- Move `current` toward `desired`. `smoothing` is the fraction closed per 1/60 s frame
--- (0 or nil = snap). Frame-rate independent: 1 - (1 - s)^(dt * 60).
function M.smooth(current, desired, dt, smoothing)
  if not current or not smoothing or smoothing <= 0 or smoothing >= 1 then return desired end
  local alpha = 1 - (1 - smoothing) ^ (math.max(dt or 0, 0) * 60)
  return {
    x = current.x + (desired.x - current.x) * alpha,
    y = current.y + (desired.y - current.y) * alpha,
    z = current.z + (desired.z - current.z) * alpha,
  }
end

--- One tick: the camera position to apply. `prev` is last tick's result (nil = snap).
--- A jump larger than `snapDistance` (teleport, cell change) snaps instead of gliding.
function M.step(prev, target, params, dt)
  local desired = M.position(target, params.yaw, params.pitch, params.distance, params.height, params.lookOffset)
  if prev then
    local dx, dy = desired.x - prev.x, desired.y - prev.y
    if (dx * dx + dy * dy) > (params.snapDistance or 3000) ^ 2 then return desired end
  end
  return M.smooth(prev, desired, dt, params.smoothing)
end

return M
