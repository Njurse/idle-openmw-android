-- scripts/idle/survival.lua
-- "What would a Morrowind character do before dying?" -- PURE.
--
-- A veteran does not just fight to zero. In order, as health falls:
--   1. drink a healing potion they carry;
--   2. cast a healing spell they know, if the magicka is there;
--   3. when death is otherwise CERTAIN: an Intervention spell/scroll (Almsivi or Divine) to be
--      pulled out of the fight, or Recall back to a marked place;
--   4. otherwise run for the nearest town, or keep fighting.
--
-- This module only DECIDES. The runtime applies the answer (scripts/runtime/survivalDrive.lua).
-- Items and spells are matched by id/name patterns because the observer's inventory rows carry no
-- effect list: that is a heuristic and `M.PATTERNS` is where to correct it.

local util = require('scripts.idle.util')

local M = {}

M.ACTION = {
  potion = 'potion', healSpell = 'healSpell', intervention = 'intervention',
  recall = 'recall', flee = 'flee',
}

M.PATTERNS = {
  healthPotion = { 'restore_health', 'restore health', 'potion_health', 'healing', 'heal_' },
  healSpell = { 'healing', 'restore health', 'heal ' },
  intervention = { 'intervention' },
  recall = { 'recall' },
}

--- Seconds apart two survival actions must be, so one potion is not drunk five times a second.
M.COOLDOWN = 3
--- Below this the potion/spell is tried; below CERTAIN_DEATH we go further.
M.HEAL_BELOW = 0.45
M.CERTAIN_DEATH = 0.2
--- Intervention/Recall is a last resort: never above this health, however fast it fell (measured
--- live: a single 30% hit at 69% health read as 'certain death' by rate alone and teleported us).
M.LAST_RESORT_BELOW = 0.3
--- A fight that will kill us within this many seconds at the current rate is certain death.
M.DEATH_HORIZON = 6

local function lower(value) return type(value) == 'string' and value:lower() or '' end

local function matches(entry, patterns)
  local id, name = lower(entry.id), lower(entry.name)
  for _, pattern in ipairs(patterns) do
    if id:find(pattern, 1, true) or name:find(pattern, 1, true) then return true end
  end
  return false
end

local STRENGTH = { b = 1, c = 2, s = 3, q = 4, e = 5 }   -- Morrowind potion grades

--- Rough strength of a potion from its id suffix (_b bargain ... _e exclusive).
function M.potionStrength(item)
  local suffix = lower(item.id):match('_([bcsqe])$')
  return STRENGTH[suffix or ''] or 2
end

--- Best health potion carried (or nil).
function M.bestPotion(inventory)
  local best
  for _, item in ipairs(inventory or {}) do
    if (item.count or 1) > 0 and (item.kind == nil or item.kind == 'potion')
       and matches(item, M.PATTERNS.healthPotion) then
      if not best or M.potionStrength(item) > M.potionStrength(best) then best = item end
    end
  end
  return best
end

--- First spell/scroll/item in `list` (spells or inventory) matching the patterns.
local function find(list, patterns)
  for _, entry in ipairs(list or {}) do
    if type(entry) == 'string' then entry = { id = entry } end
    if type(entry) == 'table' and matches(entry, patterns) then return entry end
  end
  return nil
end

--- Seconds to live at the current rate; math.huge when health is not falling.
function M.secondsToDeath(healthFraction, dropPerSecond)
  if not dropPerSecond or dropPerSecond <= 0 then return math.huge end
  return healthFraction / dropPerSecond
end

--- Is death near and likely, even if we do the obvious thing?
function M.certainDeath(state)
  local hf = state.healthFraction or 1
  if hf <= 0 then return true end
  if M.secondsToDeath(hf, state.dropPerSecond) <= M.DEATH_HORIZON then return true end
  return hf <= M.CERTAIN_DEATH and (state.danger or 0) >= 0.4
end

--- Decide what a sensible character does now.
--- @param state { healthFraction, magicka?, dropPerSecond?, danger?, inventory?, spells?,
---               healSpellCost?, lastActionAt?, now?, healBelow?, nearTown? }
--- @return { action, id?, reason }|nil
function M.decide(state)
  state = state or {}
  local hf = state.healthFraction
  if type(hf) ~= 'number' then return nil end
  local now = state.now or 0
  if state.lastActionAt and now - state.lastActionAt < M.COOLDOWN then return nil end

  local threshold = state.healBelow or M.HEAL_BELOW
  if hf > threshold and not M.certainDeath(state) then return nil end
  local inDanger = (state.danger or 0) > 0 or (state.dropPerSecond or 0) > 0

  local potion = M.bestPotion(state.inventory)
  if potion and hf <= threshold then
    return { action = M.ACTION.potion, id = potion.id,
      reason = ('health %.0f%%, drinking %s'):format(hf * 100, tostring(potion.name or potion.id)) }
  end

  local heal = find(state.spells, M.PATTERNS.healSpell)
  if heal and hf <= threshold and (state.magicka == nil or state.magicka >= (state.healSpellCost or 10)) then
    return { action = M.ACTION.healSpell, id = heal.id,
      reason = ('health %.0f%%, casting %s'):format(hf * 100, tostring(heal.id)) }
  end

  if M.certainDeath(state) and inDanger and hf <= M.LAST_RESORT_BELOW then
    local out = find(state.spells, M.PATTERNS.intervention) or find(state.inventory, M.PATTERNS.intervention)
    if out then
      return { action = M.ACTION.intervention, id = out.id,
        reason = ('certain death at %.0f%%, invoking %s'):format(hf * 100, tostring(out.id)) }
    end
    local recall = find(state.spells, M.PATTERNS.recall)
    if recall then
      return { action = M.ACTION.recall, id = recall.id, reason = 'certain death, recalling' }
    end
    return { action = M.ACTION.flee, reason = ('certain death at %.0f%%, nothing to save us: run'):format(hf * 100) }
  end

  return nil
end

--- Turn a decision into director commands.
function M.commands(decision)
  if not decision then return {} end
  if decision.action == M.ACTION.flee then return {} end   -- the flee goal already runs
  return { { type = 'survival', action = decision.action, id = decision.id, reason = decision.reason } }
end

return M
