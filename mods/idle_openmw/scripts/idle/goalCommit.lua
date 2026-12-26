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

-- ---------------------------------------------------------------------------
-- talk is not for a fight, and not for twice in a row
-- ---------------------------------------------------------------------------

M.TALK_COOLDOWN = 90     -- sim seconds before a closed dialogue may be reopened
M.COMBAT_HOLD = 8        -- sim seconds a hit keeps the character "in combat"
M.TALK_THREAT_RANGE = 600

--- Feed each tick: remembers when health dropped (taking damage = in combat).
--- @param state table from M.new()
--- @param healthFraction number|nil
--- @param now number
function M.observeDamage(state, healthFraction, now)
  if type(healthFraction) ~= 'number' then return end
  if state.lastHealth and healthFraction < state.lastHealth - 1e-6 then
    state.combatUntil = now + M.COMBAT_HOLD
  end
  state.lastHealth = healthFraction
end

--- A dialogue was closed (by us or by the player): do not reopen one at once.
--- Each dialogue closed again soon after the last one waits longer: 90 s, then 5 min, then 15 min
--- (measured live: the character walked up to the same tavern NPC and reopened Dialogue every ~15 s).
M.TALK_BACKOFF = { 90, 300, 900 }
M.TALK_STREAK_WINDOW = 1200   -- a closed dialogue this long after the last one starts the ladder over

function M.noteTalkDone(state, now)
  if state.lastTalkDone and now - state.lastTalkDone < M.TALK_STREAK_WINDOW then
    state.talkStreak = (state.talkStreak or 1) + 1
  else
    state.talkStreak = 1
  end
  state.lastTalkDone = now
  local step = math.min(state.talkStreak, #M.TALK_BACKOFF)
  state.talkCooldownUntil = now + M.TALK_BACKOFF[step]
end

--- Replace `talk` with the best goal that can act when we are in combat or just closed a dialogue.
--- @return string|nil goal, table|nil row
function M.guardTalk(state, goal, row, ranked, world, now)
  -- `quest` walks up to an NPC and opens Dialogue exactly as `talk` does, so it is held back the same way
  if goal ~= 'talk' and goal ~= 'quest' then return goal, row end
  local enemy = world and world.nearest and world.nearest.enemy
  local threatened = enemy and (enemy.distance or math.huge) < M.TALK_THREAT_RANGE
  local inCombat = threatened or now < (state.combatUntil or 0)
  local cooling = now < (state.talkCooldownUntil or 0)
  if not (inCombat or cooling) then return goal, row end
  -- fight first if it is viable, otherwise the best non-passive row
  local fight = viable(ranked, 'fight')
  if inCombat and fight then return 'fight', fight end
  for _, r in ipairs(ranked or {}) do
    if r.id ~= 'talk' and r.id ~= 'quest' and r.id ~= 'idle' and (r.need or 0) > 0 and (r.score or 0) > 0 then
      return r.id, r
    end
  end
  for _, r in ipairs(ranked or {}) do
    if r.id == 'idle' then return 'idle', r end
  end
  return goal, row
end

return M
