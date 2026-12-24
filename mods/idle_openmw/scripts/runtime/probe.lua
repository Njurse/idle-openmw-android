-- scripts/runtime/probe.lua
-- Live checks for engine behaviour the mod ASSUMES but the headless suite cannot prove.
-- Run from the dev command channel:  `probe growth` | `probe outfit` | `probe records`.
-- Each prints `idle-openmw: probe <name> PASS|FAIL <detail>` lines. Every write is undone in
-- the same call (write base+1, read back, restore), so a probe never leaves the character changed.

local util = require('scripts.idle.util')
local observer = require('scripts.runtime.observer')

local M = {}

local function line(name, ok, detail)
  return ('probe %s %s %s'):format(name, ok and 'PASS' or 'FAIL', detail or '')
end

--- Write `value`, read it back, restore the old value. Returns ok, detail.
local function roundTrip(stat, field, delta)
  local before = stat[field]
  if type(before) ~= 'number' then return false, ('%s is not a number (%s)'):format(field, type(before)) end
  local wrote, err = pcall(function() stat[field] = before + delta end)
  if not wrote then return false, ('write refused: %s'):format(tostring(err)) end
  local after = stat[field]
  pcall(function() stat[field] = before end)
  return after == before + delta, ('%s %s -> %s (readback %s), restored %s'):format(
    field, tostring(before), tostring(before + delta), tostring(after), tostring(stat[field]))
end

local function statOf(group, id, actor)
  if not group or not group[id] then return nil end
  local ok, value = pcall(group[id], actor)
  return ok and util.isObject(value) and value or nil
end

--- Run the growth checks once per call form: `self` (SelfObject) and `self.object` (LObject).
function M.growth(env)
  local out = {}
  for _, form in ipairs({ { 'self', env.self }, { 'self.object', env.self and env.self.object } }) do
    for _, text in ipairs(M.growthWith(env, form[2], form[1])) do out[#out + 1] = text end
  end
  return out
end

function M.growthWith(env, actor, form)
  local out = {}
  local function name(what) return what .. '(' .. form .. ')' end
  local npc = env.types and env.types.NPC and env.types.NPC.stats
  local skill = statOf(npc and npc.skills, 'athletics', actor)
  local ok, detail = false, 'athletics skill not readable'
  if skill then ok, detail = roundTrip(skill, 'base', 1) end
  out[#out + 1] = line(name('growth.skill'), ok, detail)

  local attribute = statOf(npc and npc.attributes, 'luck', actor)
  ok, detail = false, 'luck attribute not readable'
  if attribute then ok, detail = roundTrip(attribute, 'base', 1) end
  out[#out + 1] = line(name('growth.attribute'), ok, detail)

  local actorStats = env.types and env.types.Actor and env.types.Actor.stats
  local called, level = pcall(function() return actorStats.level(actor) end)
  ok, detail = false, 'level not readable'
  if called and util.isObject(level) then ok, detail = roundTrip(level, 'current', 1) end
  out[#out + 1] = line(name('growth.level'), ok, detail)
  return out
end

local function describeOutfit(worn)
  local parts = {}
  if util.isObject(worn) then
    for slot, item in pairs(worn) do
      parts[#parts + 1] = ('%s=%s'):format(tostring(slot), tostring(util.isObject(item) and (item.recordId or item.id) or item))
    end
  end
  table.sort(parts)
  return table.concat(parts, ',')
end

function M.outfit(env)
  local out = {}
  local actor = env.self and env.self.object
  local Actor = env.types and env.types.Actor
  local read = function() return Actor.getEquipment(actor) end
  local called, worn = pcall(read)
  if not called or not util.isObject(worn) then
    out[#out + 1] = line('outfit.read', false, tostring(worn))
    return out
  end
  local before = describeOutfit(worn)
  out[#out + 1] = line('outfit.read', before ~= '', 'worn: ' .. before)

  -- hand the SAME outfit back: proves setEquipment is allowed and keeps what it is given
  local same = {}
  for slot, item in pairs(worn) do same[slot] = item end
  -- Two call forms, reported separately: Executor:equip passes `self.object` (an LObject), while
  -- `setStance` is known to need the SelfObject itself (`openmw.self`). If only the second works,
  -- Executor:equip has the same bug setStance had and needs the same fix.
  local forms = { { 'self', env.self }, { 'self.object', actor } }
  for _, form in ipairs(forms) do
    local wrote, err = pcall(function() Actor.setEquipment(form[2], same) end)
    local _, worn2 = pcall(read)
    local after = describeOutfit(worn2)
    out[#out + 1] = line('outfit.write(' .. form[1] .. ')', wrote and after == before,
      wrote and ('after: ' .. after) or ('write refused: ' .. tostring(err)))
  end
  return out
end

function M.records(env)
  local out = {}
  local actor = env.self and env.self.object
  local weapons, armor = 0, 0
  for _, item in ipairs(observer.readInventory(env, actor)) do
    if item.kind == 'weapon' or item.kind == 'armor' then
      local figure = item.kind == 'weapon' and item.damage or item.armor
      if figure then
        if item.kind == 'weapon' then weapons = weapons + 1 else armor = armor + 1 end
      end
      out[#out + 1] = line('records.' .. item.kind, figure ~= nil,
        ('%s type=%s slot=%s %s=%s'):format(item.id, tostring(item.typeName), tostring(item.equipSlot),
          item.kind == 'weapon' and 'damage' or 'armor', tostring(figure)))
    end
  end
  if #out == 0 then out[1] = line('records', false, 'no weapon or armor carried: give the character some first') end
  return out
end

--- Run one probe by name; returns the lines (or a usage line).
function M.run(env, name)
  local fn = M[(name or ''):lower()]
  if name and (name == 'growth' or name == 'outfit' or name == 'records') then return fn(env) end
  return { 'probe needs growth | outfit | records' }
end

return M
