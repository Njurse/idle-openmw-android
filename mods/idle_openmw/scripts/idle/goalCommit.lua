-- scripts/idle/goalCommit.lua
-- A committed-goal rule: once the character starts a fight, or a walk to town, it keeps doing
-- that for a minimum time instead of re-deciding every tick.
--
-- WHY: the live log showed `fight` and `talk` trading places every few seconds (scores 0.03 vs
-- 0.02), and seek_town (0.51) beating a fight (0.20) the instant the enemy stepped out of reach.
-- The character walked toward the enemy, then away, then back: "oscillating between the enemy and
-- walking away". Scores that close flip on noise; a commitment is what stops it.
--
-- Emergencies (survive / flee) always preempt, and a held goal is dropped the moment it stops
-- being viable (no need left, e.g. the enemy is gone). A fight in progress is additionally held for
-- as long as it stays viable, so the character does not turn its back mid-fight unless the stance
-- thresholds raise `flee`.
--
-- PURE: the state table and the clock are passed in.

local M = {}

M.COMMITTED = { fight = true, seek_town = true }
M.MIN_HOLD = 5   -- sim seconds

function M.new() return { goal = nil, since = 0 } end

local function viable(ranked, id)
  for _, row in ipairs(ranked or {}) do
    if row.id == id then
      if (row.need or 0) > 0 and (row.score or 0) > 0 then return row end
      return nil
    end
  end
  return nil
end

M.THREAT_RANGE = 800   -- a hostile this close, when fight WANTS it, outranks a walk to town

--- Do not stroll off while a hostile is within reach AND the fight goal actually wants it.
--- (Suppressing seek_town outright left the character idling when fight declined the enemy.)
function M.preferFight(goal, row, ranked, world)
  if goal ~= 'seek_town' then return goal, row end
  local enemy = world and world.nearest and world.nearest.enemy
  if not (enemy and (enemy.distance or math.huge) < M.THREAT_RANGE) then return goal, row end
  local fight = viable(ranked, 'fight')
  if fight then return 'fight', fight end
  return goal, row
end

--- @param state table from M.new()
--- @param goal string|nil the goal the scorer (after hysteresis) wants
--- @param row table|nil its ranked row
--- @param ranked list all ranked rows
--- @param now number sim time
--- @param cfg table|nil  cfg.behaviour.goalHoldSeconds overrides MIN_HOLD (0 disables)
--- @return string|nil goal, table|nil row
function M.apply(state, goal, row, ranked, now, cfg)
  local hold = (cfg and cfg.behaviour and cfg.behaviour.goalHoldSeconds) or M.MIN_HOLD
  now = now or 0
  if hold <= 0 or not goal then
    state.goal, state.since = goal, now
    return goal, row
  end
  if goal == 'survive' or goal == 'flee' then
    state.goal, state.since = goal, now
    return goal, row
  end

  local current = state.goal
  if current and current ~= goal and M.COMMITTED[current] then
    local currentRow = viable(ranked, current)
    local held = (now - state.since) < hold or current == 'fight'
    if currentRow and held then return current, currentRow end
  end

  if goal ~= current then state.goal, state.since = goal, now end
  return goal, row
end

return M
