-- scripts/idle/gear.lua
-- Which carried item belongs in each slot: the pure half of "keep the best gear on".
--
-- Scores are deliberately simple and explainable (they show up in the log):
--   weapon = best listed damage, scaled by how well the character wields that weapon type
--   armor  = base armor rating (shields included; every armor type has its own slot)
-- Ranged weapons are left to the player for now (they need ammunition handled as well).
--
-- Pure: no engine, no I/O. Items are the plain tables observer.readInventory builds.

local statCrunch = require('scripts.idle.statCrunch')

local M = {}

M.UPGRADE_MARGIN = 0.10    -- an item must beat what is worn by this fraction to be worth the swap
M.VALUE_FALLBACK = 0.05    -- score per gold when a record gives no damage/armor figure

--- Weapon type name -> the skill that governs it. Ranged types are deliberately absent.
M.WEAPON_SKILL = {
  ShortBladeOneHand = 'shortblade',
  LongBladeOneHand = 'longblade', LongBladeTwoHand = 'longblade',
  BluntOneHand = 'bluntweapon', BluntTwoClose = 'bluntweapon', BluntTwoWide = 'bluntweapon',
  SpearTwoWide = 'spear',
  AxeOneHand = 'axe', AxeTwoHand = 'axe',
}

local function base(item)
  if item.damage and item.damage > 0 then return item.damage end
  return (item.value or 0) * M.VALUE_FALLBACK
end

--- Score one item for its slot, or nil when it is not something this module manages.
function M.score(item, skills)
  if type(item) ~= 'table' or not item.equipSlot then return nil end
  if item.kind == 'weapon' then
    local skillId = M.WEAPON_SKILL[item.typeName]
    if not skillId then return nil end
    local skill = statCrunch.readStat((skills or {})[skillId], statCrunch.MISSING_SKILL)
    return base(item) * (0.4 + 0.6 * math.min(skill, 100) / 100)
  end
  if item.kind == 'armor' then
    if item.armor and item.armor > 0 then return item.armor end
    return (item.value or 0) * M.VALUE_FALLBACK
  end
  return nil
end

-- ---------------------------------------------------------------------------
-- slots the PLAYER chose
-- ---------------------------------------------------------------------------
-- What the player puts on the character (from the console's inventory, or the game's own
-- window) is theirs: the automatic picker must never swap it back. We cannot see WHO changed a
-- slot, so we work it out: the picker records what it asked for, and any slot that changes to
-- something else (or empties) was the player's doing -- that slot is pinned, and stays pinned
-- until the player releases it. The first snapshot is only a baseline: whatever the character
-- starts with is fair game for the picker.

function M.newPins() return { worn = nil, expected = {}, pinned = {} } end

local function wornBySlot(inventory)
  local out = {}
  for _, item in ipairs(inventory or {}) do
    if item.equipped and item.equipSlot then out[item.equipSlot] = item.id end
  end
  return out
end

--- Note an equip the picker is about to ask for, so it is not mistaken for the player's.
function M.expect(pins, slot, id) pins.expected[slot] = id end

--- Compare this snapshot's outfit with the last. Returns the slots newly pinned, sorted.
function M.observePins(pins, inventory)
  local now = wornBySlot(inventory)
  local fresh = {}
  if pins.worn then
    local slots = {}
    for slot in pairs(now) do slots[slot] = true end
    for slot in pairs(pins.worn) do slots[slot] = true end
    for slot in pairs(slots) do
      if now[slot] ~= pins.worn[slot] then
        if pins.expected[slot] ~= nil and now[slot] == pins.expected[slot] then
          pins.expected[slot] = nil           -- our own swap landed
        elseif not pins.pinned[slot] then
          pins.pinned[slot] = true
          fresh[#fresh + 1] = slot
        end
      end
    end
    table.sort(fresh)
  end
  pins.worn = now
  return fresh
end

--- Hand a slot back to the picker.
function M.unpin(pins, slot) pins.pinned[slot] = nil end

function M.serializePins(pins)
  local list = {}
  for slot in pairs(pins.pinned) do list[#list + 1] = slot end
  table.sort(list)
  return list
end

function M.loadPins(pins, list)
  pins.pinned = {}
  for _, slot in ipairs(type(list) == 'table' and list or {}) do pins.pinned[slot] = true end
  pins.worn = nil
  return pins
end

--- The equips worth making: { { id, slot, score, replaces = <id|nil>, replacesScore } }.
--- One entry per slot, sorted by slot name so the plan is deterministic.
function M.plan(inventory, skills, margin, pinned)
  margin = margin or M.UPGRADE_MARGIN
  pinned = pinned or {}
  local worn, best = {}, {}
  for _, item in ipairs(inventory or {}) do
    local score = M.score(item, skills)
    if score then
      local slot = item.equipSlot
      if item.equipped then
        worn[slot] = { id = item.id, score = score }
      end
      local current = best[slot]
      if not current or score > current.score or (score == current.score and tostring(item.id) < tostring(current.id)) then
        best[slot] = { id = item.id, score = score, slot = slot }
      end
    end
  end
  local slots = {}
  for slot in pairs(best) do slots[#slots + 1] = slot end
  table.sort(slots)
  local out = {}
  for _, slot in ipairs(slots) do
    local candidate, current = best[slot], worn[slot]
    if not pinned[slot] and candidate.score > 0 and (not current
        or (candidate.id ~= current.id and candidate.score > current.score * (1 + margin))) then
      out[#out + 1] = {
        id = candidate.id, slot = slot, score = candidate.score,
        replaces = current and current.id or nil,
        replacesScore = current and current.score or 0,
      }
    end
  end
  return out
end

return M
