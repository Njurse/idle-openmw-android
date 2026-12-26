-- scripts/idle/chaseCap.lua
-- Do not chase what cannot be caught. PURE.
--
-- Measured live: the character set off after an enemy that was far away (across water, up a cliff,
-- behind a wall the navmesh could not cross) and spent 30 s walking in place because `fight` kept
-- winning the score. Two rules end that:
--
--   1. FAR      the target is farther than FAR_RANGE while we are pursuing it;
--   2. NO PROGRESS  we have been pursuing it for STALL_SECONDS and the gap has not closed by
--                   PROGRESS units (and we are not already in the melee range where a fight
--                   legitimately holds the distance still).
--
-- Either way the target goes on a blacklist for BAN_SECONDS and is hidden from the world view, so
-- the scorer sees no enemy and the director falls through to seek_town / explore. A blacklisted
-- enemy that comes to US (distance < NEAR_RANGE) is forgiven at once: self-defence is not a chase.

local M = {}

M.FAR_RANGE = 1200
M.STALL_SECONDS = 6
M.PROGRESS = 60        -- units the gap must close within STALL_SECONDS to count as progress
M.BAN_SECONDS = 30
M.NEAR_RANGE = 400     -- inside this a banned enemy is back on the list, and stalls are not chases

function M.new() return { banned = {}, track = nil, bans = 0, last = nil } end

--- Stable key for an enemy row (id when the engine gave one, else name).
function M.keyOf(enemy)
  if type(enemy) ~= 'table' then return nil end
  return enemy.id and tostring(enemy.id) or (enemy.name and ('name:' .. tostring(enemy.name))) or nil
end

local function ban(state, key, now, why)
  state.banned[key] = now + M.BAN_SECONDS
  state.bans = state.bans + 1
  state.last = { key = key, at = now, why = why }
  state.track = nil
  return why
end

--- Ban a target the character cannot hurt (expected hit chance ~0): hidden like a far chase, for
--- `seconds` (default 60), unless it comes close (self-defence still fights back).
function M.banHopeless(state, key, now, why, seconds)
  if not key then return nil end
  state.banned[key] = (now or 0) + (seconds or 60)
  state.bans = state.bans + 1
  state.last = { key = key, at = now, why = why }
  return why
end

--- Feed once per tick, BEFORE scoring. Mutates `world` (hides banned enemies).
--- @param state table from M.new()
--- @param world table  snapshot world: nearest.enemy, enemies
--- @param pursuing boolean  the director is currently on the fight goal
--- @param now number sim seconds
--- @return string|nil why  set on the tick a ban starts, for the log line
function M.apply(state, world, pursuing, now)
  if type(world) ~= 'table' then return nil end
  now = now or 0
  for key, untilT in pairs(state.banned) do
    if now >= untilT then state.banned[key] = nil end
  end

  local nearest = world.nearest
  local enemy = nearest and nearest.enemy
  local why

  if enemy and pursuing then
    local key = M.keyOf(enemy)
    local gap = enemy.distance
    if key and type(gap) == 'number' and not state.banned[key] then
      if gap > M.FAR_RANGE then
        why = ban(state, key, now, ('%s is %.0f away (cap %d)'):format(tostring(enemy.name or key), gap, M.FAR_RANGE))
      else
        local track = state.track
        if not track or track.key ~= key then
          state.track = { key = key, since = now, best = gap, mark = now }
        elseif gap < track.best - M.PROGRESS then
          track.best, track.mark = gap, now        -- real progress: restart the stall clock
        elseif gap > M.NEAR_RANGE and (now - track.mark) >= M.STALL_SECONDS then
          why = ban(state, key, now, ('no progress toward %s for %.0fs (%.0f away)')
            :format(tostring(enemy.name or key), now - track.mark, gap))
        end
      end
    end
  elseif not pursuing then
    state.track = nil
  end

  -- hide what is banned (unless it has come close: that is a defence, not a chase)
  local function hidden(row)
    local key = M.keyOf(row)
    return key and state.banned[key] and not ((row.distance or math.huge) < M.NEAR_RANGE)
  end
  -- `world.enemies` is a COUNT and `world.enemies_nearby` the list (idleDirector.lua)
  if type(world.enemies_nearby) == 'table' then
    local kept = {}
    for _, row in ipairs(world.enemies_nearby) do
      if not hidden(row) then kept[#kept + 1] = row end
    end
    local dropped = #world.enemies_nearby - #kept
    world.enemies_nearby = kept
    if type(world.enemies) == 'number' then world.enemies = math.max(0, world.enemies - dropped) end
    -- with nothing left to fight there is nothing to fear: do not keep fleeing a banned enemy
    if #kept == 0 and dropped > 0 then world.danger = 0 end
    if nearest and nearest.enemy and hidden(nearest.enemy) then
      local best
      for _, row in ipairs(kept) do
        if not best or (row.distance or math.huge) < (best.distance or math.huge) then best = row end
      end
      nearest.enemy = best and { id = best.id, name = best.name, position = best.position,
        distance = best.distance, object = best.object } or nil
    end
  elseif nearest and nearest.enemy and hidden(nearest.enemy) then
    nearest.enemy = nil
  end
  if nearest and not nearest.enemy and type(world.opportunities) == 'table' then
    world.opportunities.enemy = 0
  end
  return why
end

return M
