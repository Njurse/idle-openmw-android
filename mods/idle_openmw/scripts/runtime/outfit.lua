-- scripts/runtime/outfit.lua
-- Taking things OFF the character: the engine half of the app's "unequip".
--
-- executor.lua already owns putting things on (Executor:equip); it is a large file, so the new verb
-- lives here and the executor only delegates. The mechanics are the same and worth restating:
-- `types.Actor.setEquipment` takes the WHOLE outfit, so removing one slot means rebuilding the
-- table from what is worn now without that slot, and it needs `openmw.self`, NOT `self.object`
-- (measured live, see docs/progression.md).

local util = require('scripts.idle.util')

local M = {}

local function safe(fn, ...)
  local ok, value = pcall(fn, ...)
  if ok then return value end
  return nil
end

--- Take the item in `slotName` off. `env` is the runtime environment (env.types, env.self).
--- @return boolean ok
--- @return string|nil why, when it did not happen
function M.unequip(env, actor, slotName)
  local types = env and env.types
  local slots = types and types.Actor and types.Actor.EQUIPMENT_SLOT
  local slotValue = slots and slots[slotName]
  if type(slotValue) ~= 'number' then return false, ('unknown equipment slot %s'):format(tostring(slotName)) end

  local valid = {}
  for _, number in pairs(slots) do valid[number] = true end

  local outfit = {}
  local worn = safe(function() return types.Actor.getEquipment(actor) end)
  if util.isObject(worn) then
    for slot, item in pairs(worn) do
      if valid[slot] and util.isObject(item) then outfit[slot] = item end
    end
  end
  if outfit[slotValue] == nil then return false, ('nothing is worn in %s'):format(slotName) end
  outfit[slotValue] = nil

  local selfActor = util.isObject(env.self) and env.self or actor
  local ok = pcall(function() types.Actor.setEquipment(selfActor, outfit) end)
  if not ok then return false, ('the engine refused to take off %s'):format(slotName) end
  return true
end

return M
