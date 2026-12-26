-- scripts/idleChargen.lua
-- GLOBAL script: applies a character sheet. It is global because the fork's
-- `types.Player.setCharacter` / `finishCharGen` and `world.createRecord` are global-only.
-- All logic lives in scripts/runtime/chargenApply.lua (injected env, headless-tested); this file
-- only wires the engine modules and the two events:
--   IdleOpenMW_Chargen         player -> global   { sheet = {...}, finish = bool }
--   IdleOpenMW_ChargenApplied  global -> player   { ok, summary, errors, applied, mismatches, ... }

local types = require('openmw.types')
local world = require('openmw.world')
local core = require('openmw.core')

local apply = require('scripts.runtime.chargenApply')

local function log(message)
  pcall(print, 'idle-openmw: ' .. message)
end

local eventHandlers = {}

eventHandlers['IdleOpenMW_Chargen'] = function(data)
  data = data or {}
  local player = world.players and world.players[1]
  local ok, result = pcall(apply.apply, { types = types, world = world, player = player },
    data.sheet, { finish = data.finish == true })
  if not ok then result = { ok = false, errors = { 'chargen threw: ' .. tostring(result) } } end

  if result.ok then
    log(('chargen applied: %s'):format(tostring(result.summary)))
    local a = result.applied or {}
    log(('chargen readback: name=%s race=%s class=%s female=%s birthSign=%s head=%s hair=%s'):format(
      tostring(a.name), tostring(a.race), tostring(a.class), tostring(a.female), tostring(a.birthSign),
      tostring(a.head), tostring(a.hair)))
    log(('chargen verified=%s finished=%s'):format(tostring(#(result.mismatches or {}) == 0),
      tostring(result.finished)))
    for _, m in ipairs(result.mismatches or {}) do log('chargen MISMATCH ' .. m) end
  else
    log('chargen FAILED: ' .. table.concat(result.errors or { '?' }, '; '))
  end

  if player and type(player.sendEvent) == 'function' then
    pcall(player.sendEvent, player, 'IdleOpenMW_ChargenApplied', {
      ok = result.ok, summary = result.summary, errors = result.errors,
      mismatches = result.mismatches, finished = result.finished,
    })
  end
end

return { eventHandlers = eventHandlers }
