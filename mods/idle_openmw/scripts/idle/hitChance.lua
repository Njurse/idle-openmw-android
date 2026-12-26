-- scripts/idle/hitChance.lua
-- Morrowind's melee hit chance, so a run can compare "expected" with "observed". PURE.
--
-- MWMechanics::getHitChance (apps/openmw/mwmechanics/combat.cpp):
--   attacker = (weapon skill + 0.2 * agility + 0.1 * luck) * fatigueTerm(attacker)
--   defender = (0.2 * agility + 0.1 * luck) * fatigueTerm(target) + sanctuary
--   chance   = clamp(attacker - defender, 0, 100)
--   fatigueTerm = fFatigueBase - fFatigueMult * (1 - current / max)  =  0.75 + 0.5 * current / max
-- (GMST defaults fFatigueBase 1.25, fFatigueMult 0.5.)

local M = {}

--- @param fatigue number current
--- @param max number
function M.fatigueTerm(fatigue, max)
  if type(fatigue) ~= 'number' or type(max) ~= 'number' or max <= 0 then return 1 end
  local ratio = math.max(0, math.min(1, fatigue / max))
  return 0.75 + 0.5 * ratio
end

--- @param a { skill, agility, luck, fatigue, fatigueMax, targetAgility, targetLuck, targetFatigue, targetFatigueMax, sanctuary }
--- @return number percent 0..100
function M.expected(a)
  a = a or {}
  local attacker = ((a.skill or 0) + 0.2 * (a.agility or 0) + 0.1 * (a.luck or 0))
    * M.fatigueTerm(a.fatigue, a.fatigueMax)
  local defender = (0.2 * (a.targetAgility or 0) + 0.1 * (a.targetLuck or 0))
    * M.fatigueTerm(a.targetFatigue, a.targetFatigueMax) + (a.sanctuary or 0)
  return math.max(0, math.min(100, attacker - defender))
end

return M
