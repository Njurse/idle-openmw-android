-- scripts/runtime/survivalDrive.lua
-- The engine half of scripts/idle/survival.lua: apply what the pure module decided.
--
--   potion / an Intervention scroll in the pack -> global event `UseItem` {object, actor, force}
--       (docs/source/reference/lua-scripting/events.rst: "The actor will use (e.g. equip or consume)
--       the object"), the same path the inventory window takes.
--   healSpell / intervention / recall (a KNOWN spell) -> Lua cannot ready and cast a spell for the
--       player (docs/status.md, the WindowManager caveat). The substitute is the documented one:
--       apply the spell record's own effects to ourselves through `Actor.activeSpells(self):add`,
--       and pay its magicka cost. That is a stand-in for casting, not casting; every use logs the
--       engine's own answer so a refusal is never mistaken for success.

local util = require('scripts.idle.util')

local M = {}

local function safeCall(fn, ...)
  local ok, value = pcall(fn, ...)
  if ok then return value end
  return nil, value
end

function M.install(Executor)

  --- Spell record by id (nil when the engine does not know it).
  function Executor:_spellRecord(id)
    local core = self.env.core
    local records = core and core.magic and core.magic.spells and core.magic.spells.records
    if not records then return nil end
    return safeCall(function() return records[id] end)
  end

  function Executor:_useInventoryItem(id)
    local inventory = self:_inventory()
    local object = inventory and inventory.find and safeCall(function() return inventory:find(id) end)
    if not util.isObject(object) then return false, ('%s is not carried'):format(tostring(id)) end
    local core = self.env.core
    if not (core and type(core.sendGlobalEvent) == 'function') then return false, 'no sendGlobalEvent' end
    local actor = self:_player()
    local ok, err = pcall(core.sendGlobalEvent, 'UseItem', { object = object, actor = actor, force = true })
    if not ok then return false, tostring(err) end
    return true
  end

  --- Apply a known spell to ourselves; returns ok, why.
  function Executor:_applySpell(id)
    local record = self:_spellRecord(id)
    if not record then return false, ('spell %s is not in the game data'):format(tostring(id)) end
    local types = self.env.types
    local selfActor = util.isObject(self.env.self) and self.env.self or self:_player()
    local magicka = safeCall(function() return types.Actor.stats.dynamic.magicka(selfActor) end)
    local cost = tonumber(record.cost) or 0
    if magicka and cost > 0 then
      local current = tonumber(magicka.current) or 0
      if current < cost then return false, ('not enough magicka for %s (%d of %d)'):format(id, current, cost) end
    end
    local indexes = {}
    for index = 1, #(record.effects or {}) do indexes[#indexes + 1] = index - 1 end
    if #indexes == 0 then return false, ('spell %s has no effects'):format(id) end
    local active = safeCall(function() return types.Actor.activeSpells(selfActor) end)
    if not active then return false, 'no activeSpells' end
    local ok, err = pcall(function()
      active:add({ id = id, effects = indexes, name = record.name, stackable = false, temporary = true })
    end)
    if not ok then return false, tostring(err) end
    if magicka and cost > 0 then
      pcall(function() magicka.current = magicka.current - cost end)
    end
    return true
  end

  --- Test fixture: put health at `fraction` of its maximum (the `hurt` dev verb).
  function Executor:setHealthFraction(fraction)
    fraction = math.max(0.01, math.min(1, fraction))
    local actor = self.env.self or self:_player()
    local dynamic = self.env.types and self.env.types.Actor and self.env.types.Actor.stats
      and self.env.types.Actor.stats.dynamic
    local stat = safeCall(dynamic and dynamic.health, actor)
    if not (util.isObject(stat) and type(stat.base) == 'number') then return false, 'no health stat' end
    local ok, err = pcall(function() stat.current = math.floor(stat.base * fraction) end)
    if not ok then return false, tostring(err) end
    return true, ('health set to %d of %d'):format(math.floor(stat.base * fraction), stat.base)
  end

  --- Execute a { type = 'survival', action, id, reason } command.
  function Executor:_survival(command)
    local action, id = command.action, command.id
    local ok, why
    if action == 'potion' then
      ok, why = self:_useInventoryItem(id)
    elseif action == 'healSpell' or action == 'intervention' or action == 'recall' then
      ok, why = self:_useInventoryItem(id)          -- a scroll or enchanted item in the pack
      if not ok then ok, why = self:_applySpell(id) end
    else
      return
    end
    self.applied.survival = (self.applied.survival or 0) + (ok and 1 or 0)
    self:log(('Survival %s %s: %s'):format(tostring(action), tostring(id),
      ok and 'applied' or ('failed - ' .. tostring(why))), ok and 'good' or 'warn')
  end
end

return M
