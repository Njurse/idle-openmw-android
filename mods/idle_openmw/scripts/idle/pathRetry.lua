-- scripts/idle/pathRetry.lua
-- What to do when a walk cannot be completed: "no route", "the path ran out short", "stuck".
--
-- PURE: plain tables in, plain tables out, no engine, no clock (callers pass `now`).
--
-- WHY THIS EXISTS
-- ---------------
-- A live run showed a route that failed 11279 times in a row (nearby.findPath status 4,
-- "no path") and was never given up on, so it wedged the whole move queue: no later move,
-- including the hop toward a town, could ever start. Repeating the same failed request is
-- not a retry. Each stage here changes the APPROACH, in this order:
--
--   1. snap     re-aim at the nearest reachable navmesh point to the destination
--   2. straight steer in a straight line at the destination for a short while
--               (the navmesh may simply be missing a bit the character can walk)
--   3. sidestep walk to a random point 300-800 units away, then re-path from there
--               (the character may be wedged against geometry; a new origin often unsticks it)
--   4. giveup   remember the destination as unreachable for a while and tell the director,
--               so it can pick another goal instead of asking for the same walk again
--
-- The executor (scripts/runtime/moveRecovery.lua) turns each returned action into controls.

local util = require('scripts.idle.util')
local rngMod = require('scripts.idle.rng')

local M = {}

M.DEFAULTS = {
  failLimit = 3,          -- consecutive findPath failures before the approach is changed
  stuckSeconds = 12,      -- no meaningful movement for this long = stuck (per route)
  straightSeconds = 5,    -- how long the straight-line steer runs
  straightStallSeconds = 2.5, -- ...and it ends early if the character is not moving
  sidestepMin = 300,
  sidestepMax = 800,
  sidesteps = 2,          -- how many random re-origins before giving up
  forgetSeconds = 120,    -- how long a given-up destination stays "unreachable"
  blockRadius = 300,      -- a new move this close to an unreachable point is refused
}

local Retry = {}
Retry.__index = Retry

--- @param opts table|nil overrides for M.DEFAULTS plus { rng = <scripts.idle.rng instance> }
function M.new(opts)
  opts = opts or {}
  local cfg = {}
  for key, value in pairs(M.DEFAULTS) do cfg[key] = value end
  for key in pairs(M.DEFAULTS) do
    if type(opts[key]) == 'number' then cfg[key] = opts[key] end
  end
  return setmetatable({
    cfg = cfg,
    rng = opts.rng or rngMod.new(opts.seed or 1),
    dest = nil, snapDone = false, straightDone = false, sidesteps = 0,
    streak = 0, attempts = 0,
  }, Retry)
end

--- Start a fresh walk to `dest` (forgets everything about the last one).
function Retry:begin(dest)
  self.dest = dest and util.copy(dest) or nil
  self.snapDone, self.straightDone = false, false
  self.sidesteps, self.streak, self.attempts = 0, 0, 0
  return self
end

--- Feed the route's per-frame status. Returns true when the APPROACH should change now.
--- A single failed frame is not a verdict (a repath can fail once and succeed next frame);
--- `failLimit` of them in a row is. 'stuck' and 'short' are already verdicts.
function Retry:observe(status)
  if status == 'failed' then
    self.streak = self.streak + 1
    return self.streak >= self.cfg.failLimit
  elseif status == 'moving' then
    self.streak = 0
    return false
  end
  return status == 'stuck' or status == 'short'
end

--- The next thing to try.
--- @param position table {x,y,z} where the character is now (the sidestep is relative to it)
--- @param reason string what went wrong ('failed' | 'stuck' | 'short' | ...)
--- @param opts table|nil { canSnap = boolean } -- false when the nav port cannot snap
--- @return table action { kind = 'snap'|'straight'|'sidestep'|'giveup', dest=?, seconds=?, attempts, reason }
function Retry:failed(position, reason, opts)
  self.streak = 0
  self.attempts = self.attempts + 1
  local cfg = self.cfg

  if not self.snapDone then
    self.snapDone = true
    if not (opts and opts.canSnap == false) then
      return { kind = 'snap', dest = self.dest, attempts = self.attempts, reason = reason }
    end
  end

  if not self.straightDone then
    self.straightDone = true
    return { kind = 'straight', dest = self.dest, seconds = cfg.straightSeconds,
             attempts = self.attempts, reason = reason }
  end

  if self.sidesteps < cfg.sidesteps and position then
    self.sidesteps = self.sidesteps + 1
    local angle = self.rng:uniform(0, 2 * math.pi)
    local radius = self.rng:uniform(cfg.sidestepMin, cfg.sidestepMax)
    return {
      kind = 'sidestep',
      -- same bearing convention as steering: x = sin, y = cos
      dest = { x = (position.x or 0) + math.sin(angle) * radius,
               y = (position.y or 0) + math.cos(angle) * radius,
               z = position.z or 0 },
      attempts = self.attempts, reason = reason,
    }
  end

  return { kind = 'giveup', dest = self.dest, attempts = self.attempts, reason = reason }
end

-- ---------------------------------------------------------------------------
-- "I could not get there" memory, shared by the executor and the director
-- ---------------------------------------------------------------------------

--- Remember a destination as unreachable until now + ttl. Returns the list.
function M.remember(list, dest, now, ttl)
  list = list or {}
  if not dest then return list end
  list[#list + 1] = { x = dest.x or 0, y = dest.y or 0, z = dest.z or 0,
                      expires = (now or 0) + (ttl or M.DEFAULTS.forgetSeconds) }
  -- bounded: the oldest entries fall off
  while #list > 16 do table.remove(list, 1) end
  return list
end

--- Forget every remembered give-up within `radius` of `dest` (default: the block radius).
--- An explicit order from the player outranks the executor's earlier failure: without this a tap on
--- a door near a place the character once gave up on was silently dropped by the director, which
--- fell through to some other goal. Returns how many entries were forgotten.
function M.forget(list, dest, radius)
  if type(list) ~= 'table' or not dest then return 0 end
  radius = radius or M.DEFAULTS.blockRadius
  local removed, i = 0, 1
  while i <= #list do
    local gap = util.distance(list[i], dest)
    if gap and gap <= radius then
      table.remove(list, i)
      removed = removed + 1
    else
      i = i + 1
    end
  end
  return removed
end

--- The entries still in force at `now`, as plain {x,y,z} points (the shape the snapshot carries).
--- Prunes `list` in place.
function M.active(list, now)
  local out = {}
  if type(list) ~= 'table' then return out end
  local i = 1
  while i <= #list do
    if (list[i].expires or 0) <= (now or 0) then
      table.remove(list, i)
    else
      out[#out + 1] = { x = list[i].x, y = list[i].y, z = list[i].z }
      i = i + 1
    end
  end
  return out
end

--- Is `dest` within `radius` of any point in `points`?
function M.isUnreachable(points, dest, radius)
  if type(points) ~= 'table' or not dest then return false end
  radius = radius or M.DEFAULTS.blockRadius
  for _, point in ipairs(points) do
    local gap = util.distance(point, dest)
    if gap and gap <= radius then return true end
  end
  return false
end

--- Does this command list begin by walking somewhere recently found unreachable?
--- (The director uses it to drop such a plan and pick another goal.)
function M.blocksCommands(commands, points, radius)
  if type(points) ~= 'table' or #points == 0 then return false end
  for _, command in ipairs(commands or {}) do
    if command.type == 'move' and command.dest then
      return M.isUnreachable(points, command.dest, radius)
    end
  end
  return false
end

return M
