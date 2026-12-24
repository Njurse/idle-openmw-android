-- scripts/runtime/growth.lua
-- Applies character growth to the engine: skill training and level-ups.
-- Split out of executor.lua so that file does not grow further. The decisions
-- (which skill, which attributes) are made by the pure scripts/idle/progression.lua;
-- this file only writes the numbers, guarded the same way the executor guards
-- every engine write.

local util = require('scripts.idle.util')
local progression = require('scripts.idle.progression')

local M = {}

local function stat(group, id, actor)
  if not group or not group[id] then return nil end
  local ok, value = pcall(group[id], actor)
  if ok and util.isObject(value) then return value end
  return nil
end

--- Stat WRITES are SelfObject-only in the engine (the same rule setStance and the dynamic stats
--- follow; see tests/mocks/openmw.lua selfOnlyWrites), and `openmw.self.object` is an LObject.
--- So take the stat from `openmw.self` itself when there is one. UNVERIFIED live for skills,
--- attributes and level: `probe growth` (scripts/runtime/probe.lua) reports both forms.
local function writer(env, actor)
  if util.isObject(env.self) then return env.self end
  return actor
end

--- Add `gain` of a skill point to `skillId`, rolling whole points into `base`.
--- Returns true plus whether a whole point was earned, or false when unreadable.
function M.trainSkill(env, actor, skillId, gain)
  local stats = env.types and env.types.NPC and env.types.NPC.stats
  actor = writer(env, actor)
  local skill = stat(stats and stats.skills, skillId, actor)
  if not skill then return false end
  local base, progress, earned = progression.advanceSkill(skill.base or 0, skill.progress or 0, gain)
  local ok = pcall(function()
    if earned then skill.base = base end
    skill.progress = progress
  end)
  return ok, earned
end

--- Apply a level-up plan ({ {attribute=, to=}, ... }) and bump the level by one.
--- Returns the number of attributes written, or nil when the level cannot be set.
function M.levelUp(env, actor, plan)
  actor = writer(env, actor)
  local actorStats = env.types and env.types.Actor and env.types.Actor.stats
  local level = actorStats and actorStats.level and select(2, pcall(actorStats.level, actor))
  if not util.isObject(level) then return nil end
  local stats = env.types and env.types.NPC and env.types.NPC.stats
  local written = 0
  for _, pick in ipairs(plan or {}) do
    local attribute = stat(stats and stats.attributes, pick.attribute, actor)
    if attribute and pcall(function() attribute.base = pick.to end) then written = written + 1 end
  end
  if not pcall(function() level.current = (level.current or 1) + 1 end) then return nil end
  return written
end

return M
