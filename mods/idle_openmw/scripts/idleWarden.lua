-- scripts/idleWarden.lua
-- GLOBAL script. The acting half of the guardian (scripts/idle/guardian.lua).
--
-- Why this is a separate GLOBAL script instead of more code in idleDirector.lua:
-- the only two actions that can rescue an unattended run are both global-only --
--   * GameObject:teleport -- "Can be called only from a global script", core.lua:255
--   * menu.loadGame      -- menu.lua:34
-- A PLAYER script cannot call either. So *detection* stays in idleDirector.lua
-- (where `self` is the player) and the decision arrives here as a global event:
-- core.sendGlobalEvent -> eventHandlers, the contract in overview.rst:264.
--
-- Verified shapes (docs/openmw-lua-api.md §10):
--   GameObject:teleport(cellOrName, position, options)          core.lua:258-273
--     cellOrName: a Cell, a cell NAME, or '' for the default exterior worldspace.
--                 For an exterior the engine derives the cell from `position`.
--     options:    { rotation = Transform, onGround = boolean }
--     Caveat:     deferred -- "the effect is not immediate; the position will be
--                 updated only in the next frame".
--   menu.loadGame(directory, slotName)                          menu.lua:34
--   menu.getCurrentSaveDir()                                    menu.lua:44
--   world.players -- always exactly one element in single-player, world.lua:15
--   PLAYER.setTeleportingEnabled(player, state)                 types.lua:1334

local core = require('openmw.core')
local world = require('openmw.world')
local types = require('openmw.types')
local util = require('openmw.util')
-- `openmw.menu` is declared `@context menu` (menu.lua:3), so a GLOBAL script cannot
-- require it at load time: doing so killed this entire script with
-- "Can't start Global[scripts/idlewarden.lua]; Lua error: module not found: openmw.menu".
-- Resolve it lazily, and treat its absence as "the reload rescue is unavailable"
-- rather than a crash that would take the teleport rescue down with it.
local function menuModule()
  local ok, module = pcall(require, 'openmw.menu')
  if ok then return module end
  return nil
end

local function player()
  return (world.players and world.players[1]) or nil
end

local function log(message)
  print('[idle-openmw/warden] ' .. tostring(message))
end

--- Bring the player back to full in every pool.
--- A respawn that restores only health would drop them straight back into a
--- fight with no fatigue to run on, which is how a "rescue" becomes a loop.
--- Writes are pcall-guarded: a pool we cannot touch must not abort the rescue.
local function restorePools(actor)
  for _, pool in ipairs({ 'health', 'magicka', 'fatigue' }) do
    pcall(function()
      local stat = types.Actor.stats.dynamic[pool](actor)
      if stat and type(stat.base) == 'number' and type(stat.current) == 'number' then
        stat.current = stat.base
      end
    end)
  end
end

--- Teleport the player back into the last settlement we were safe in, alive.
local function respawn(data)
  local actor = player()
  if not actor then return false, 'no player object' end
  local spot = data and data.safeSpot
  if not spot or not spot.position then return false, 'no safe spot remembered yet' end

  -- If teleporting is disabled for this player the call would silently do
  -- nothing, so permit it first.
  pcall(function() types.PLAYER.setTeleportingEnabled(actor, true) end)

  local position = util.vector3(
    spot.position.x or 0, spot.position.y or 0, spot.position.z or 0)

  -- '' means the default exterior worldspace. Deliberately NOT a stored Cell
  -- reference: Cell handles go stale across save/load, and a settlement is an
  -- exterior, so the engine picking the cell from `position` is both simpler and
  -- more robust. See §10 for why this is the right call.
  local cellOrName = spot.cellName or ''
  actor:teleport(cellOrName, position, { onGround = true })

  restorePools(actor)
  return true, spot.name
end

--- Load a save slot. Used only when guardian.onDeath == 'reload'.
local function reload(data)
  local menu = menuModule()
  if not menu then
    return false, 'openmw.menu is not available in this script context'
  end
  local dir = data and data.saveDir
  if not dir then
    local ok, current = pcall(function() return menu.getCurrentSaveDir() end)
    if ok then dir = current end
  end
  local slot = data and data.saveSlot
  if not dir then return false, 'no save directory known' end
  if not slot then return false, 'guardian.saveSlot is not configured' end
  menu.loadGame(dir, slot)
  return true, slot
end

--- Move items or gold -- the economy actions a PLAYER script structurally cannot do.
---
--- `openmw.world` is a global-only module ("Provides an interface to the game world for global
--- scripts", world.lua:3-4), so `world.createObject` does not exist in idleDirector.lua, and
--- `GameObject:remove` / `moveInto` are registered only for `GObject` -- "Only for global
--- scripts" (objectbindings.cpp:399-400). The player script therefore ASKS for these over the same
--- event channel as the guardian, and the result is reported back to it.
local function economy(data)
  local actor = player()
  if not actor then return false, 'no player object' end
  local inventory = types.Actor.inventory(actor)
  if not inventory then return false, 'no player inventory' end
  local op = data and data.op

  if op == 'gold' then
    local amount = math.floor(tonumber(data.amount) or 0)
    if amount <= 0 then return false, 'nothing to give' end
    local money = world.createObject('gold_001', amount)
    if not money then return false, 'could not create gold' end
    money:moveInto(inventory)
    return true, amount .. ' gold'
  end

  if op == 'give' then
    local count = math.floor(tonumber(data.count) or 0)
    local recordId = tostring(data.recordId)
    if count <= 0 then return false, 'nothing to give' end
    local item = world.createObject(recordId, count)
    if not item then return false, 'could not create ' .. recordId end
    item:moveInto(inventory)
    return true, count .. ' x ' .. recordId
  end

  if op == 'take' then
    local count = math.floor(tonumber(data.count) or 0)
    local recordId = tostring(data.recordId)
    if count <= 0 then return false, 'nothing to take' end
    local object = inventory:find(recordId)
    if not object then return false, 'not carried: ' .. recordId end
    local have = math.min(count, tonumber(object.count) or 1)
    object:remove(have)
    return true, have .. ' x ' .. recordId
  end

  return false, 'unknown economy op: ' .. tostring(op)
end

local eventHandlers = {}

-- Sent by idleDirector.lua when guardian.assess() returns a global-only action.
eventHandlers['IdleOpenMW_Guardian'] = function(data)
  local action = data and data.action
  local ok, detail

  if action == 'respawn' then
    ok, detail = respawn(data)
  elseif action == 'reload' then
    ok, detail = reload(data)
  else
    -- 'heal' and 'retreat' are handled in the player script, which can write its
    -- own stats. Anything else is a bug, and silence would hide it.
    log('ignoring unsupported action: ' .. tostring(action))
    return
  end

  if ok then
    log(('%s applied %s'):format(action, detail and ('(' .. tostring(detail) .. ')') or ''))
  else
    log(('%s failed: %s'):format(tostring(action), tostring(detail)))
  end

  -- Tell the player script, so it can drop its fight/flee state and start
  -- planning again from the new position rather than from a stale one.
  core.sendGlobalEvent('IdleOpenMW_GuardianApplied', {
    action = action,
    ok = ok and true or false,
    detail = detail,
  })
end

-- Sent by idleDirector.lua for the economy actions a PLAYER script cannot perform.
eventHandlers['IdleOpenMW_Economy'] = function(data)
  local called, ok, detail = pcall(economy, data)
  if not called then ok, detail = false, tostring(ok) end
  log(('economy %s: %s'):format(
    tostring(data and data.op),
    ok and tostring(detail) or ('FAILED - ' .. tostring(detail))))

  core.sendGlobalEvent('IdleOpenMW_EconomyApplied', {
    op = data and data.op,
    ok = ok and true or false,
    detail = detail,
  })
end

-- ---------------------------------------------------------------------------
-- global-only verbs
--
-- The player script that serves the bridge cannot touch `openmw.world` (world.lua:3 says
-- global), so anything the engine will only let a global script do has to be done HERE. This
-- is the seed of the write layer: same idea, same shape, one verb at a time.
-- ---------------------------------------------------------------------------

--- Read a small text file from the data folder without requiring a player context.
local function readTextFile(name)
  local ok, vfs = pcall(require, 'openmw.vfs')
  if not ok or type(vfs) ~= 'table' or type(vfs.open) ~= 'function' then return nil end
  local read, text = pcall(function()
    local handle = vfs.open(name)
    if not handle then return nil end
    local data = handle:read('*a')
    handle:close()
    return data
  end)
  if not read or type(text) ~= 'string' then return nil end
  return text
end

--- Resolve an engine module, treating USERDATA as a module.
---
--- `openmw.world` and `openmw.core` are engine USERDATA in 0.51, not Lua tables, so a
--- `type(module) == 'table'` check rejects a perfectly good module and the caller reports
--- "(none)" / "unknown" -- a false negative that looks like an answer. This project has now hit
--- that exact mistake three times (docs/ui-inventory.md lesson 3); the mod's own `util.isObject`
--- is the check that gets it right.
local util = require('scripts.idle.util')

local function moduleOf(name)
  local ok, module = pcall(require, name)
  if not ok or module == nil then return nil end
  if util.isObject(module) then return module end
  return nil
end

local function worldModule() return moduleOf('openmw.world') end
local function coreModule() return moduleOf('openmw.core') end

local function isPaused()
  local core = coreModule()
  if not core or type(core.isWorldPaused) ~= 'function' then return nil end
  local ok, paused = pcall(core.isWorldPaused)
  if ok and type(paused) == 'boolean' then return paused end
  return nil
end

local function applySpeed(commandText)
  -- speed <n>: testing-only simulation speed (scripts/idle/simSpeed.lua). Never persisted: the
  -- engine resets the scale to 1 on a new game or load.
  local simSpeed = require('scripts.idle.simSpeed')
  local world = worldModule()
  local text = (commandText or ''):match('^%S+%s*(.*)$')
  local want = simSpeed.clamp(simSpeed.parse(text))
  if not (world and type(world.setSimulationTimeScale) == 'function') then
    log('global: this engine has no world.setSimulationTimeScale')
  elseif not want then
    local ok, now = pcall(world.getSimulationTimeScale)
    local core = coreModule()
    local _, simNow = pcall(function() return core.getSimulationTime() end)
    log('global: simTime = ' .. tostring(simNow))
    log('global: speed needs a number (' .. simSpeed.MIN .. '..' .. simSpeed.MAX .. '); applied scale is now ' .. tostring(ok and now))
  else
    local ok, err = pcall(world.setSimulationTimeScale, want)
    log('global: speed -> requested ' .. tostring(want) .. (ok and ' ok' or (' FAILED ' .. tostring(err))))
    local core = coreModule()
    local _, applied = pcall(world.getSimulationTimeScale)
    local _, simNow = pcall(function() return core.getSimulationTime() end)
    log(('global: speed state: scale before the engine applies the queued change = %s, simTime = %s'):format(tostring(applied), tostring(simNow)))
  end
end

eventHandlers['IdleOpenMW_Speed'] = function(data)
  applySpeed('speed ' .. tostring(type(data) == 'table' and data.text or ''))
end

--- Run one global-only verb. Returns true when the verb was ours.
local function runGlobalVerb(verb, commandText)
  if verb == 'speed' then applySpeed(commandText); return true end
  local world = worldModule()
  if verb == 'unpause' then
    if not world or type(world.unpause) ~= 'function' then
      log('global: this engine has no world.unpause')
      return true
    end
    -- the empty tag is the default: `world.pause()` and `world.unpause()` without a tag use
    -- it, so a script that paused with the default tag is released by this call
    local ok, err = pcall(world.unpause, '')
    log('global: unpause -> ' .. (ok and 'ok' or tostring(err))
      .. ', paused=' .. tostring(isPaused()))
    return true
  end
  if verb == 'pause' then
    if not world or type(world.pause) ~= 'function' then
      log('global: this engine has no world.pause')
      return true
    end
    local ok, err = pcall(world.pause, 'idle-dev')
    log('global: pause -> ' .. (ok and 'ok' or tostring(err))
      .. ', paused=' .. tostring(isPaused()))
    return true
  end
  if verb == 'paused' then
    log('global: paused=' .. tostring(isPaused()))
    return true
  end
  return false
end

--- Poll the dev command file for verbs only a global script can perform.
---
--- `dt` is useless here: a PAUSED world is handed dt=0 on every frame (measured), which is
--- exactly when we most want to unpause it. So the throttle counts FRAMES.
local devCommandFrame = 0
local lastCommand = nil

local function onUpdate()
  devCommandFrame = devCommandFrame + 1
  if devCommandFrame % 30 ~= 0 then return end          -- roughly twice a second at 60fps

  local text = readTextFile('dev_command.txt')
  if not text then return end
  local command = text:gsub('%s+$', '')
  if command == '' or command == lastCommand then return end
  lastCommand = command

  local verb = command:match('^(%S+)')
  if verb and verb ~= 'heartbeat' and verb ~= 'telemetry' and verb ~= 'ui'
    and verb ~= 'dump' and verb ~= 'note' and verb ~= 'stop' then
    if not runGlobalVerb(verb, command) then
      log('global: unknown dev verb ' .. tostring(verb))
    end
  end
end

-- ---------------------------------------------------------------------------
-- WHY is the world stopped?
--
-- core.isWorldPaused() (corebindings.cpp:66 -> timeManager->isPaused()) answers THAT it is
-- stopped. world.getPausedTags() answers WHY, by name: the time manager keeps a SET of pause
-- tags, and the game is paused until every tag is removed (world.lua:126-141, binding at
-- worldbindings.cpp:92-98, where an omitted tag defaults to "paused").
--
-- This matters because "the world is paused" is not actionable on its own -- the mod spent a
-- whole session reading it as "a message box is up" when it may equally be a cinematic, a
-- loading screen, or the game's own chargen. The tags name the owner, and the owner decides
-- whether clearing it is our business or not.
--
-- Only a GLOBAL script can ask: `openmw.world` is global-only, so the player script that serves
-- the bridge sends an event here and this prints the answer.
-- ---------------------------------------------------------------------------

--- The pause tags, sorted, plus WHY we might not know them.
---
--- Returns `tags, note`. The two are separate on purpose: "no tags" and "cannot read the tags"
--- are different answers, and collapsing them is exactly the mistake this mod keeps making --
--- it printed "(none)" for a world it simply could not question. A caller must be able to tell
--- "the world is not paused by anything" from "ask someone else".
local function pauseTags()
  local world = worldModule()
  if not world then return {}, 'openmw.world is not available in this script context' end
  if type(world.getPausedTags) ~= 'function' then
    -- an older engine, or a context that does not bind it
    return {}, 'this engine has no world.getPausedTags'
  end
  local ok, got = pcall(world.getPausedTags)
  if not ok then return {}, 'world.getPausedTags threw: ' .. tostring(got) end
  if type(got) ~= 'table' then
    return {}, 'world.getPausedTags returned ' .. type(got) .. ', not a table'
  end
  local tags = {}
  -- the engine hands back a set (tag -> tag), so collect the values and sort for stable output
  for key, value in pairs(got) do
    tags[#tags + 1] = tostring(value ~= nil and value or key)
  end
  table.sort(tags)
  return tags, nil
end

--- Can this context see the pause flag at all? In the GLOBAL script context
--- `core.isWorldPaused` is documented "Not available in load scripts" (core.lua:46) and is in
--- fact absent here, so "paused=nil" must not be read as "not paused".
local function pauseFlag()
  local core = coreModule()
  if not core then return nil, 'openmw.core is not available in this script context' end
  if type(core.isWorldPaused) ~= 'function' then return nil, 'this context has no core.isWorldPaused' end
  local ok, paused = pcall(core.isWorldPaused)
  if not ok or type(paused) ~= 'boolean' then return nil, 'core.isWorldPaused did not answer' end
  return paused, nil
end

eventHandlers['IdleOpenMW_PauseTags'] = function()
  local tags, tagNote = pauseTags()
  local paused, pauseNote = pauseFlag()
  log(string.format('global: pause tags = %s%s; paused = %s%s',
    #tags > 0 and table.concat(tags, ', ') or '(none)',
    tagNote and (' [cannot tell: ' .. tagNote .. ']') or '',
    paused == nil and 'unknown' or tostring(paused),
    pauseNote and (' [cannot tell: ' .. pauseNote .. ']') or ''))
  return tags
end

--- Unpause, by tag. Clearing a tag is only ours to do when we own it: the caller says which
--- tag it wants released, and the default tries the engine's own default ("paused") plus the
--- empty tag the engine uses when a script pauses without naming one.
eventHandlers['IdleOpenMW_Unpause'] = function(data)
  local world = worldModule()
  if not (world and type(world.unpause) == 'function') then
    log('global: this engine has no world.unpause')
    return
  end
  local before, beforeNote = pauseTags()
  local wanted = (type(data) == 'table' and data.tag) or nil
  local tries = wanted and { wanted } or { 'paused', '' }
  for _, tag in ipairs(tries) do
    pcall(world.unpause, tag)
  end
  local after, afterNote = pauseTags()
  local paused, pauseNote = pauseFlag()
  log(string.format('global: unpause(%s) -> paused = %s%s, tags %s -> %s%s',
    wanted or table.concat(tries, '/'),
    paused == nil and 'unknown' or tostring(paused),
    pauseNote and (' [cannot tell: ' .. pauseNote .. ']') or '',
    #before > 0 and table.concat(before, ',') or '(none)',
    #after > 0 and table.concat(after, ',') or '(none)',
    (beforeNote or afterNote) and (' [cannot tell: ' .. tostring(beforeNote or afterNote) .. ']') or ''))
end

return { eventHandlers = eventHandlers, engineHandlers = { onUpdate = onUpdate } }
