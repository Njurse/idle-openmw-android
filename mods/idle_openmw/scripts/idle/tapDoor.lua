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
            locked = door.locked == true, isTeleport = door.isTeleport, gap = gap,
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
  intent.label = 'enter ' .. tostring(name) .. ' (the building you tapped)'
  return intent
end

return M
