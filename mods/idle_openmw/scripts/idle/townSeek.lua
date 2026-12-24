-- scripts/idle/townSeek.lua
-- "Out in the wild with nobody around? Head for the nearest town." -- PURE.
--
-- WHY A GAZETTEER
-- ---------------
-- The engine only has the cells around the player loaded, so there is nothing to
-- search for "the nearest settlement" at run time. Morrowind's towns do not move,
-- so a short list of (name, exterior grid cell) is enough. World position of a
-- grid cell is grid * 8192 (one cell is 8192 units); we aim for its middle.
--
-- The grid values are APPROXIMATE, which is fine: we only need to get close enough
-- for the engine to load the town's cell, at which point settlement.lua says "this
-- is a settlement" and the goal drops away. Correct or extend the list without code
-- changes through `cfg.behaviour.extraTowns = { { name=, gridX=, gridY= }, ... }`.
--
-- HOW IT WALKS
-- ------------
-- Pathfinding only works over loaded ground, so we never ask for the whole trip at
-- once: each decision is a hop of at most HOP units toward the town. The next
-- decision picks the next hop from wherever we ended up.
--
-- Switch it off with `cfg.behaviour.seekTown = false`.

local settlement = require('scripts.idle.settlement')

local M = {}

M.CELL = 8192
--: longest single hop, in units; roughly one cell, so the destination stays on loaded ground
M.HOP = 6000
--: closer than this to a town's middle there is nothing left to do
M.ARRIVED = 1500
M.THREAT_RANGE = 1500   -- a hostile this close is the fight's business, not a reason to keep walking

M.TOWNS = {
  { name = 'Seyda Neen', gridX = -2, gridY = -9 },
  { name = 'Pelagiad',   gridX = 0,  gridY = -7 },
  { name = 'Hla Oad',    gridX = -5, gridY = -8 },
  { name = 'Balmora',    gridX = -3, gridY = -2 },
  { name = 'Gnaar Mok',  gridX = -8, gridY = 3 },
  { name = 'Caldera',    gridX = -3, gridY = 2 },
  { name = 'Suran',      gridX = 3,  gridY = -6 },
  { name = 'Ald-ruhn',   gridX = -2, gridY = 6 },
  { name = 'Vivec',      gridX = 3,  gridY = -10 },
}

local function middle(town)
  return {
    name = town.name,
    x = town.gridX * M.CELL + M.CELL / 2,
    y = town.gridY * M.CELL + M.CELL / 2,
  }
end

--- All known towns as world points, including any the config adds.
function M.towns(cfg)
  local out = {}
  for _, town in ipairs(M.TOWNS) do out[#out + 1] = middle(town) end
  local extra = cfg and cfg.behaviour and cfg.behaviour.extraTowns
  if type(extra) == 'table' then
    for _, town in ipairs(extra) do
      if type(town.gridX) == 'number' and type(town.gridY) == 'number' then out[#out + 1] = middle(town) end
    end
  end
  return out
end

function M.enabled(cfg)
  return not (cfg and cfg.behaviour and cfg.behaviour.seekTown == false)
end

--- The closest town to a position, with its distance. nil without a position.
function M.nearest(position, cfg)
  if type(position) ~= 'table' or type(position.x) ~= 'number' or type(position.y) ~= 'number' then
    return nil
  end
  local best, bestDistance
  for _, town in ipairs(M.towns(cfg)) do
    local dx, dy = town.x - position.x, town.y - position.y
    local d = math.sqrt(dx * dx + dy * dy)
    if not bestDistance or d < bestDistance then best, bestDistance = town, d end
  end
  if not best then return nil end
  return best, bestDistance
end

--- The next hop toward a town: a point at most `hop` units away along the straight line.
function M.hop(position, town, hop)
  hop = hop or M.HOP
  local dx, dy = town.x - position.x, town.y - position.y
  local d = math.sqrt(dx * dx + dy * dy)
  if d <= hop then return { x = town.x, y = town.y, z = position.z or 0 } end
  local k = hop / d
  return { x = position.x + dx * k, y = position.y + dy * k, z = position.z or 0 }
end

--- Read the player's surroundings into the small fact the goal needs.
--- @return { wilderness = boolean, town = {name,x,y}?, distance = number?, dest = point? }
function M.assess(player, cfg, world)
  local out = { wilderness = false }
  if not M.enabled(cfg) or type(player) ~= 'table' then return out end
  local kind = settlement.classify(player.cell, {
    cfg = cfg, friendlyNearby = world and world.friendlies or 0,
  })
  if kind ~= settlement.KIND.wilderness then return out end
  local town, distance = M.nearest(player.position, cfg)
  if not town then return out end
  out.wilderness = true
  out.town, out.distance = town, distance
  if distance > M.ARRIVED then out.dest = M.hop(player.position, town) end
  return out
end

--- The scored goal. Modest need: anything urgent (survive, flee, fight) outranks it.
M.GOAL = {
  id = 'seek_town',
  categories = {},
  need = function(_, world)
    local town = world and world.town
    if not (town and town.dest) then return 0 end
    -- never stroll off while a hostile is within reach: that is the fight's call (or flee's)
    local enemy = world.nearest and world.nearest.enemy
    if enemy and (enemy.distance or math.huge) < M.THREAT_RANGE then return 0 end
    return 0.5
  end,
  opportunity = function() return 1.0 end,
  reason = function(_, world)
    local town = world and world.town
    return town and town.town and ('heading for ' .. town.town.name) or 'no town known'
  end,
}

--- What the director should do when it picks the goal.
function M.commands(world)
  local town = world and world.town
  if not (town and town.dest) then return {} end
  return { { type = 'move', dest = town.dest, run = false } }
end

--- Put the goal into the scorer. Safe to call twice.
--- (goalScoring.register asserts through busted's `assert`, which does not exist in the
--- engine, so this appends directly.)
function M.install(goalScoring)
  if goalScoring.get(M.GOAL.id) then return end
  goalScoring.GOALS[#goalScoring.GOALS + 1] = M.GOAL
end

return M
