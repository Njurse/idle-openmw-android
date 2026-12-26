-- scripts/runtime/combatDrive.lua
-- The engine half of scripts/idle/combatMove.lua: swing for real, strafe, and kite.
--
-- An `attack` activate no longer sets `controls.use` once (a single sticky press is one endless
-- charge that never lands). It registers a combat target; this runs every frame from
-- Executor:update, asks combatMove what to do, and writes movement / sideMovement / use / aim.
-- The director re-issues the attack every tick, which refreshes the target; if it stops (the goal
-- changed, the target died) the drive lets go within a moment and releases the controls.

local combatMove = require('scripts.idle.combatMove')
local pathfinder = require('scripts.idle.pathfinder')
local util = require('scripts.idle.util')
local hitChance = require('scripts.idle.hitChance')
local gear = require('scripts.idle.gear')
local equipment = require('scripts.idle.equipment')

local M = {}

M.STALE = 3.5        -- seconds without a refresh (the director re-issues the attack once per 2 s tick)
M.FIST_REACH = 120
M.BLADE_REACH = 160
M.HOPELESS_BELOW = 15   -- expected hit chance (percent) under which a fight is not worth starting

local function safeCall(fn, ...)
  local ok, value = pcall(fn, ...)
  if ok then return value end
  return nil
end

local function pos(object, fallback)
  local p = object ~= nil and safeCall(function() return object.position end) or nil
  p = p or fallback
  if not p then return nil end
  local ok, x, y, z = pcall(function() return p.x, p.y, p.z end)   -- NOT safeCall: that keeps one value
  if not ok or type(x) ~= 'number' or type(y) ~= 'number' then return nil end
  return { x = x, y = y, z = type(z) == 'number' and z or 0 }
end

function M.install(Executor)

  --- Health of an actor object as a plain number, or nil.
  function Executor:_healthOf(object)
    local types = self.env.types
    local stats = types and types.Actor and types.Actor.stats
    local health = stats and stats.dynamic and stats.dynamic.health
    if type(health) ~= 'function' or object == nil then return nil end
    return safeCall(function() return health(object).current end)
  end

  --- Fatigue of an actor object as a plain number, or nil.
  --- Bare hands do not hurt HEALTH: hand-to-hand damages fatigue (and only a knocked-down target
  --- takes health damage), so a fist fight read through health alone looks like every blow missed.
  function Executor:_fatigueOf(object)
    local types = self.env.types
    local stats = types and types.Actor and types.Actor.stats
    local fatigue = stats and stats.dynamic and stats.dynamic.fatigue
    if type(fatigue) ~= 'function' or object == nil then return nil end
    return safeCall(function() return fatigue(object).current end)
  end

  --- Targets the swing log judged unhittable since the last call (the director bans them).
  function Executor:drainHopeless()
    local out = self.hopeless or {}
    self.hopeless = nil
    return out
  end

  --- Own fatigue as a fraction of its maximum, or nil.
  function Executor:_fatigueFractionOfSelf()
    local types = self.env.types
    local fatigue = types and types.Actor and types.Actor.stats and types.Actor.stats.dynamic
      and types.Actor.stats.dynamic.fatigue
    if type(fatigue) ~= 'function' then return nil end
    local stat = safeCall(function() return fatigue(self.env.self) end)
    if not stat then return nil end
    local current = safeCall(function() return stat.current end)
    local max = safeCall(function() return stat.base end)
    if type(current) ~= 'number' or type(max) ~= 'number' or max <= 0 then return nil end
    return current / max
  end

  function Executor:_healthFractionOfSelf()
    local types = self.env.types
    local stats = types and types.Actor and types.Actor.stats
    local health = stats and stats.dynamic and stats.dynamic.health
    local me = self:_player()
    if type(health) ~= 'function' or me == nil then return 1 end
    local cur, max = safeCall(function() local h = health(me); return h.current, h.base end)
    if type(cur) == 'number' and type(max) == 'number' and max > 0 then return util.clamp(cur / max, 0, 1) end
    return 1
  end

  --- Weapon reach in world units: the record's `reach` times the combat distance, else a default.
  function Executor:_weaponReach()
    local weapon = self:_findWeapon()
    if weapon then
      local reach = safeCall(function() return weapon.type.record(weapon).reach end)
      if type(reach) == 'number' and reach > 0 then
        return util.clamp(reach * 128, M.FIST_REACH, 260)
      end
      return M.BLADE_REACH
    end
    return M.FIST_REACH
  end

  --- Expected hit chance now (Morrowind's formula, scripts/idle/hitChance.lua) with the numbers it
  --- used, for the swing log: lets a run tell "unlucky / unskilled" from "the swing is broken".
  function Executor:_hitInfo(object)
    local types = self.env.types
    local me = self.env.self
    if not (types and me) then return nil end
    local function attr(actor, id)
      return safeCall(function() return types.Actor.stats.attributes[id](actor).modified end)
    end
    local weapon = self:_findWeapon()
    local skillId = 'handtohand'
    if weapon then
      local record = safeCall(function() return weapon.type.record(weapon) end)
      local resolved = record and equipment.resolve(weapon.type, record, types) or {}
      skillId = gear.WEAPON_SKILL[resolved.typeName or ''] or 'longblade'
    end
    local skill = safeCall(function() return types.NPC.stats.skills[skillId](me).modified end)
    local fat = safeCall(function() return types.Actor.stats.dynamic.fatigue(me) end)
    local tfat = object ~= nil and safeCall(function() return types.Actor.stats.dynamic.fatigue(object) end) or nil
    local info = {
      skillId = skillId, skill = skill, agility = attr(me, 'agility'), luck = attr(me, 'luck'),
      fatigue = fat and fat.current, fatigueMax = fat and (fat.base or fat.current),
      targetAgility = object ~= nil and attr(object, 'agility') or nil,
      targetLuck = object ~= nil and attr(object, 'luck') or nil,
      targetFatigue = tfat and tfat.current, targetFatigueMax = tfat and (tfat.base or tfat.current),
    }
    info.expected = hitChance.expected(info)
    return info
  end

  --- An attack command arrived: fight this target (refreshes the target every call).
  function Executor:_combatEngage(target, now)
    local combat = self.combat
    local id = target and (target.id or target.name)
    if not combat or combat.id ~= id then
      combat = {
        id = id,
        mover = combatMove.new(((self.cfg.debug and self.cfg.debug.seed) or 1) + 7),
        swings = 0,
      }
      self.combat = combat
      self:log(('Fighting %s (strafe + kite)'):format(tostring(id)), 'info')
    end
    combat.target = target
    combat.seen = now
  end

  --- Drop the fight and let go of every control it used.
  function Executor:_combatEnd()
    if self.combat then
      self.combat = nil
      self:_releaseControls()
    end
  end

  --- Per frame. Returns true while it owns the controls.
  function Executor:_combatStep(dt, now)
    local combat = self.combat
    if not combat then return false end
    if now - (combat.seen or now) > M.STALE then
      self:_combatEnd()
      return false
    end
    -- walking to the target (the approach) is the route's job
    if self:isMoving() then return false end
    local controls = self:_controls()
    local self_ = self.env.self
    if not controls or not self_ then return false end

    local target = combat.target or {}
    local object = target.object
    -- A dead target ends the fight at once: the drive would otherwise keep circling and swinging at
    -- a corpse until the director's next tick dropped the attack. Say so, so a run shows the kill.
    local isDead = self.env.types and self.env.types.Actor and self.env.types.Actor.isDead
    if object ~= nil and type(isDead) == 'function' and safeCall(isDead, object) == true then
      -- the blow that killed it was still waiting for its result check: it landed
      if combat.pendingCheck then
        combat.landed = (combat.landed or 0) + 1
        combat.pendingCheck = nil
      end
      self:log(('Defeated %s (%d swings, %d landed, expected %.1f)'):format(
        tostring(combat.id), combat.swings or 0, combat.landed or 0,
        (combat.expectedSum or 0) / 100), 'good')
      self.applied.kills = (self.applied.kills or 0) + 1
      self:_combatEnd()
      return false
    end
    local here = pos(self_) or { x = 0, y = 0, z = 0 }
    local there = pos(object, target.position)
    if not there then return false end

    local yawNow = self:_yawNow()
    local aim = pathfinder.steering(here, there, yawNow or 0, { currentPitch = (self:_pitchNow()) or 0 })

    local out = combatMove.step(combat.mover, dt, {
      position = here, target = there, reach = self:_weaponReach(),
      healthFraction = self:_healthFractionOfSelf(),
      fatigueFraction = self:_fatigueFractionOfSelf(),
      stance = (self.cfg.behaviour and self.cfg.behaviour.stance) or 'normal',
      yawDelta = aim.yawDelta,
    })

    controls.yawChange = aim.yawChange
    controls.pitchChange = aim.pitchChange
    controls.movement = out.movement
    controls.sideMovement = out.side
    controls.run = false

    local attack = self:_attackType('Chop') or self:_attackType('Any')
    local none = self:_attackType('NoAttack')
    if out.use and attack ~= nil then
      pcall(function() controls.use = attack end)
    elseif none ~= nil then
      pcall(function() controls.use = none end)
    end

    if out.flipped then
      self:log(('Strafe -> %s'):format(combat.mover.side > 0 and 'right' or 'left'), 'info')
    end
    if out.swung then
      combat.swings = combat.swings + 1
      self.applied.attacks = (self.applied.attacks or 0) + 1
      combat.hpBefore = combat.hpAfterLast or self:_healthOf(object)
      combat.fatBefore = combat.fatAfterLast or self:_fatigueOf(object)
      combat.pendingCheck = now + 1.2
      combat.hpMin, combat.fatMin = nil, nil
      self:log(('Swing %d at %s (target health %s, dist %.0f dz %.0f yawErr %.2f reach %.0f)'):format(
        combat.swings, tostring(combat.id), tostring(combat.hpBefore), aim.distance, aim.verticalDistance,
        aim.yawDelta, self:_weaponReach()), 'info')
      local info = self:_hitInfo(object)
      if info then
        combat.expectedSum = (combat.expectedSum or 0) + info.expected
        -- three swings in a row that cannot land (under 15%): hand the target to the director to avoid
        combat.hopelessRun = info.expected < M.HOPELESS_BELOW and (combat.hopelessRun or 0) + 1 or 0
        if combat.hopelessRun >= 3 and not combat.hopelessSent then
          combat.hopelessSent = true
          self.hopeless = self.hopeless or {}
          local key = target.id and tostring(target.id) or (target.name and ('name:' .. tostring(target.name))) or nil
          self.hopeless[#self.hopeless + 1] = { key = key,
            why = ('%s: expected hit chance %.0f%% (skill %s vs agility %s)'):format(
              tostring(combat.id), info.expected, tostring(info.skill), tostring(info.targetAgility)) }
        end
        self:log(('  chance: %s %s agi %s luck %s fat %s/%s vs agi %s luck %s fat %s/%s => expected %.0f%%'):format(
          info.skillId, tostring(info.skill), tostring(info.agility), tostring(info.luck),
          tostring(info.fatigue and math.floor(info.fatigue)), tostring(info.fatigueMax and math.floor(info.fatigueMax)),
          tostring(info.targetAgility), tostring(info.targetLuck),
          tostring(info.targetFatigue and math.floor(info.targetFatigue)),
          tostring(info.targetFatigueMax and math.floor(info.targetFatigueMax)), info.expected), 'info')
      end
      self:log(('  me (%.0f,%.0f,%.0f) target (%.0f,%.0f,%.0f) from %s; use=%s stance=%s'):format(
        here.x, here.y, here.z, there.x, there.y, there.z,
        (safeCall(function() return object.position end) and 'object' or 'snapshot'),
        tostring(controls.use), tostring(safeCall(function()
          return self.env.types.Actor.getStance(self:_player()) end))), 'info')
    elseif out.event == 'retreat' then
      self:log('Backing off: health low', 'warn')
    end
    if out.kiteStarted then self:log('Kite: stepping back', 'info') end
    if combat.pendingCheck then
      -- watch the whole window, not one instant: a hit that the target regenerates or that lands
      -- before the check is still a hit
      local h, f = self:_healthOf(object), self:_fatigueOf(object)
      if type(h) == 'number' and (not combat.hpMin or h < combat.hpMin) then combat.hpMin = h end
      if type(f) == 'number' and (not combat.fatMin or f < combat.fatMin) then combat.fatMin = f end
    end
    if combat.pendingCheck and now >= combat.pendingCheck then
      local after = combat.hpMin or self:_healthOf(object)
      local fatAfter = combat.fatMin or self:_fatigueOf(object)
      combat.hpMin, combat.fatMin = nil, nil
      combat.hpAfterLast = after
      combat.fatAfterLast = fatAfter
      local landed = (type(after) == 'number' and type(combat.hpBefore) == 'number' and after < combat.hpBefore)
        or (type(fatAfter) == 'number' and type(combat.fatBefore) == 'number' and fatAfter <= combat.fatBefore - 1.5)
      if landed then combat.landed = (combat.landed or 0) + 1 end
      self:log(('Swing result: target health %s -> %s, fatigue %s -> %s (%s; %d of %d landed)'):format(
        tostring(combat.hpBefore), tostring(after),
        tostring(combat.fatBefore and ('%.0f'):format(combat.fatBefore)),
        tostring(fatAfter and ('%.0f'):format(fatAfter)),
        landed and 'HIT' or 'miss', combat.landed or 0, combat.swings), 'info')
      combat.pendingCheck = nil
    end
    return true
  end
end

return M
