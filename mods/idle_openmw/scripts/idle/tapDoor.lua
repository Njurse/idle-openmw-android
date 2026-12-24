-- scripts/idle/tapDoor.lua
-- "I tapped a house" -- walk to its DOOR instead of into its wall. PURE.
--
-- tapMove.intent only knows what a pick IS. A tap on a wall, roof or other static is a tap on a
-- building, and walking to the hit point means walking into the wall until the stuck timer
-- gives up. The person tapping meant "go in there": so find the door that belongs to that spot.
--
-- Choosing the door: among doors within `radius` of the hit point, prefer the nearest to the hit,
-- and prefer one on the near side (the side the player/camera is on), because the tap landed on
-- the face that is visible, and that face's door is the one that looks like it belongs to it.

local tapMove = require('scripts.idle.tapMove')

local M = {}

M.RADIUS = 1500        -- how far from the tapped spot a door still counts as "that building's"
M.FAR_SIDE_PENALTY = 400  -- distance charged to a door on the far side of the tapped spot

local function point(value)
  if value == nil then return nil end
  local ok, x, y, z = pcall(function() return value.x, value.y, value.z end)
  if not ok or type(x) ~= 'number' or type(y) ~= 'number' then return nil end
  return { x = x, y = y, z = type(z) == 'number' and z or 0 }
end

local function dist2d(a, b)
  local dx, dy = a.x - b.x, a.y - b.y
  return math.sqrt(dx * dx + dy * dy)
end

--- The door that belongs to the tapped spot, or nil.
--- @param hit {x,y,z}
--- @param from {x,y,z}|nil the player, for the near-side preference
--- @param doors list of { position, object?, name?, id?, locked?, isTeleport? }
--- @return table|nil door (with .position normalised to a plain table and .gap = distance to the hit)
function M.choose(hit, from, doors, cfg)
  hit = point(hit)
  if not hit then return nil end
  from = point(from)
  local radius = (cfg and cfg.radius) or M.RADIUS
  local best, bestScore
  for _, door in ipairs(doors or {}) do
    local at = point(door.position)
    if at then
      local gap = dist2d(hit, at)
      if gap <= radius then
        local score = gap
        if from then
          -- near side: the door is not behind the tapped spot as seen from the player
          local toDoorX, toDoorY = at.x - hit.x, at.y - hit.y
          local toFromX, toFromY = from.x - hit.x, from.y - hit.y
          if toDoorX * toFromX + toDoorY * toFromY < 0 then
            score = score + ((cfg and cfg.farSidePenalty) or M.FAR_SIDE_PENALTY)
          end
        end
        if not bestScore or score < bestScore then
          best, bestScore = {
            position = at, object = door.object, name = door.name, id = door.id,
            locked = door.locked == true, isTeleport = door.isTeleport, gap = gap, yaw = door.yaw,
          }, score
        end
      end
    end
  end
  return best
end

--- Rewrite the intent of a tap on a building.
--- @param pick the pick (kind 'world', structure = true)
--- @return table|nil intent  nil means "no door nearby: carry on with the ordinary tap"
function M.intent(pick, player, doors, cfg)
  if type(pick) ~= 'table' or not pick.hit or not pick.structure then return nil end
  local door = M.choose(pick.position, player and player.position, doors, cfg)
  if not door then return nil end
  local name = door.name or door.id or 'the door'
  if door.locked then
    -- stop in front of it; do not activate (the activation would only rattle the lock)
    local dest = tapMove.approach(door.position, player and player.position, cfg and cfg.standoff)
    return { kind = 'walk', dest = dest, run = false, locked = true, door = door,
      label = ('walk to %s (locked)'):format(tostring(name)) }
  end
  local intent = tapMove.intent({
    hit = true, position = door.position, kind = 'door', name = name, id = door.id, object = door.object,
  }, player, cfg)
  intent.viaBuilding = true
  intent.door = door
  intent.label = 'enter ' .. tostring(name) .. ' (the building you tapped)'
  return intent
end

-- ---------------------------------------------------------------------------
-- WHERE to stand
-- ---------------------------------------------------------------------------
-- `tapMove.approach` backs off 96 units along the line to the PLAYER. That point is on the
-- navmesh only by luck: a door sits in a wall, the player may be behind the building, and the
-- point can land inside a wall or on a roof. Then the route's destination snaps somewhere
-- unreachable and the walk fails ("re-aimed", "walking straight", "sidestepping") forever.
--
-- So generate candidate standing points in a ring around the door (the door's own front and back
-- first, because a door opens onto open ground on at least one side), snap each to the navmesh,
-- and keep the one that is REACHABLE and closest to walk to. The decision is pure; the navmesh is
-- the injected `nav` port (`findPath(from, to) -> ok, points`, `snap(point) -> point|nil`).

M.APPROACH_RADII = { 130, 100, 160 }  -- all inside the ~190 activation distance, beyond the door slab
M.REACH = 175                        -- a standing point farther than this from the door cannot use it
M.MAX_SNAP_DRIFT = 70                -- a point the navmesh had to drag farther than this was in a wall

--- Candidate standing points around a door.
--- @param doorPos {x,y,z}
--- @param yaw number|nil the door's facing in radians (nil: unknown, use the compass)
--- @return list of { x, y, z, tag }
function M.approachPoints(doorPos, yaw, cfg)
  local at = point(doorPos)
  if not at then return {} end
  local radii = (cfg and cfg.approachRadii) or M.APPROACH_RADII
  local base = type(yaw) == 'number' and yaw or 0
  -- front, back, then the sides, then the diagonals
  local turns = { 0, math.pi, math.pi / 2, -math.pi / 2,
    math.pi / 4, -math.pi / 4, 3 * math.pi / 4, -3 * math.pi / 4 }
  local out = {}
  for _, radius in ipairs(radii) do
    for i, turn in ipairs(turns) do
      local a = base + turn
      out[#out + 1] = { x = at.x + math.sin(a) * radius, y = at.y + math.cos(a) * radius,
        z = at.z, tag = ('r%d#%d'):format(radius, i) }
    end
  end
  return out
end

local function pathLength(from, points, last)
  local length, prev = 0, from
  for _, p in ipairs(points or {}) do
    local q = point(p)
    if q then length = length + dist2d(prev, q); prev = q end
  end
  if last then length = length + dist2d(prev, last) end
  return length
end

--- The standing point to walk to, or nil when none is reachable.
--- @param door { position, yaw? }
--- @param from {x,y,z} where the player is now
--- @param nav { findPath, snap }
--- @return table|nil result { point, length, tag, tried, reachable } (nil point: see .reason)
function M.resolveApproach(door, from, nav, cfg)
  local at = point(door and door.position)
  from = point(from)
  if not (at and from and nav and nav.snap and nav.findPath) then
    return { reason = 'no navmesh', tried = 0, reachable = 0 }
  end
  local reach = (cfg and cfg.reach) or M.REACH
  local drift = (cfg and cfg.maxSnapDrift) or M.MAX_SNAP_DRIFT
  local candidates = M.approachPoints(at, door.yaw, cfg)
  -- the door's own spot last: snapped, it is the nearest walkable ground to the hinge
  candidates[#candidates + 1] = { x = at.x, y = at.y, z = at.z, tag = 'door' }

  local best, tried, reachable = nil, 0, 0
  for _, candidate in ipairs(candidates) do
    tried = tried + 1
    local snapped = point(nav.snap(candidate))
    if snapped and dist2d(snapped, candidate) <= drift and dist2d(snapped, at) <= reach then
      local ok, points = nav.findPath(from, snapped, { tolerance = 32 })
      if ok then
        reachable = reachable + 1
        local length = pathLength(from, points, snapped)
        if not best or length < best.length then
          best = { point = snapped, length = length, tag = candidate.tag }
        end
      end
    end
  end
  if not best then return { reason = 'no reachable approach', tried = tried, reachable = 0 } end
  best.tried, best.reachable = tried, reachable
  return best
end

--- Re-aim a door intent at a standing point that is actually reachable.
--- @return boolean replaced, table result
function M.aim(intent, door, from, nav, cfg)
  local result = M.resolveApproach(door, from, nav, cfg)
  if result.point then
    intent.dest = result.point
    intent.approachTag = result.tag
  end
  return result.point ~= nil, result
end

return M
