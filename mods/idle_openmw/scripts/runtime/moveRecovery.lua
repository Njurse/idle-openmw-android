-- scripts/runtime/moveRecovery.lua
-- The engine half of scripts/idle/pathRetry.lua: what the executor does when a walk fails.
--
-- `install(Executor)` adds methods; the executor calls them from its move entry points:
--
--   _recoveryBegin(dest, arrive)   a move starts: fresh retry state
--   _recover(reason, here, now)    the walk failed: change the approach  -> true | false, why
--   _recoveryStep(here, now)       drive the straight-line stage one frame
--   _cancelMove()                  drop the active walk (route, straight stage, retry state)
--   _moveGoalDiffers(dest)         is `dest` a different walk from the one in flight?
--   unreachableList(now)           destinations recently given up on (for the director)
--
-- Stage state lives in `self.rec`:
--   { retry, dest, arrive, mode = 'route'|'straight', hop = bool, untilT, lastPos, lastMoveAt }

local pathRetry = require('scripts.idle.pathRetry')
local util = require('scripts.idle.util')

local M = {}

local function at(point)
  if not point then return 'nil' end
  return ('%.0f,%.0f,%.0f'):format(point.x or 0, point.y or 0, point.z or 0)
end

function M.install(Executor)

  function Executor:_retryOptions()
    local behaviour = (self.cfg and self.cfg.behaviour) or {}
    local out = { rng = self.rng }
    for key in pairs(pathRetry.DEFAULTS) do
      if type(behaviour[key]) == 'number' then out[key] = behaviour[key] end
    end
    return out
  end

  function Executor:_recoveryBegin(dest, arrive)
    local retry = pathRetry.new(self:_retryOptions())
    retry:begin(dest)
    self.rec = { retry = retry, dest = util.copy(dest), arrive = arrive, mode = 'route', hop = false }
  end

  --- True while a walk is in flight in ANY stage (a route, or the straight-line steer).
  function Executor:isMoving()
    if self.route and self.route:isActive() then return true end
    return self.rec ~= nil and self.rec.mode == 'straight'
  end

  function Executor:_cancelMove()
    if self.route then self.route:clear() end
    self.rec = nil
    self:_releaseControls()
  end

  --- Is `dest` a different walk from the one in flight? Same slack the route itself uses, so an
  --- identical order every director tick is not mistaken for a new one.
  function Executor:_moveGoalDiffers(dest)
    local current = (self.rec and self.rec.dest)
      or (self.route and self.route.requestedTarget)
    if not current or not dest then return true end
    local slack = ((self.cfg.behaviour or {}).repathDistance or 256) * 0.5
    local drift = util.distance(current, dest)
    return drift == nil or drift >= slack
  end

  --- The player ordered a walk here: drop earlier give-ups near it so the order is tried.
  function Executor:forgetUnreachable(dest)
    return pathRetry.forget(self.unreachable, dest)
  end

  function Executor:unreachableList(now)
    return pathRetry.active(self.unreachable, now or 0)
  end

  --- Give up for good: remember the place, say so, stop walking.
  function Executor:_giveUp(action, here, now)
    local retry = self.rec and self.rec.retry
    local dest = (self.rec and self.rec.dest) or action.dest
    self.unreachable = pathRetry.remember(self.unreachable or {}, dest, now,
      retry and retry.cfg.forgetSeconds)
    self.gaveUp = (self.gaveUp or 0) + 1
    self.lastGiveUp = { dest = dest and util.copy(dest) or nil, at = now, reason = action.reason }
    self:_cancelMove()
    self:log(('Could not reach the destination (%s; gave up after %d tries, dest %s, here %s)')
      :format(tostring(action.reason), action.attempts or 0, at(dest), at(here)), 'warn')
  end

  --- A walk failed. Pick the next approach and start it.
  --- @return boolean started, string|nil why
  function Executor:_recover(reason, here, now, depth)
    depth = (depth or 0) + 1
    local rec = self.rec
    if not rec or depth > 8 then
      self:_cancelMove()
      return false, 'no recovery state'
    end
    if self.route then self.route:clear() end
    rec.hop = false

    local canSnap = self.route and self.route.nav and type(self.route.nav.snap) == 'function'
    -- a STUCK character is not helped by re-aiming at the same place from the same spot: go
    -- straight to the stages that change where it is standing or how it moves
    if reason == 'stuck' then canSnap = false end
    local action = rec.retry:failed(here, reason, { canSnap = canSnap })

    if action.kind == 'giveup' then
      self:_giveUp(action, here, now)
      return false, ('gave up: %s'):format(tostring(reason))
    end

    if action.kind == 'snap' then
      local snapped = self.route.nav.snap(rec.dest)
      if snapped then
        self:log(('Retrying: re-aimed at the nearest reachable point %s'):format(at(snapped)), 'info')
        rec.mode = 'route'
        self.route:setTarget(snapped, { arriveTolerance = rec.arrive })
        local status = self.route:update(here, now)
        if status.status == 'moving' then return true end
        if status.status == 'arrived' then return true end
      end
      return self:_recover(reason, here, now, depth)
    end

    if action.kind == 'straight' then
      self:log(('Retrying: walking straight at the destination for %.0fs'):format(action.seconds), 'info')
      rec.mode = 'straight'
      rec.untilT = (now or 0) + action.seconds
      rec.lastPos = util.copy(here)
      rec.lastMoveAt = now or 0
      return true
    end

    -- sidestep: walk somewhere else first, then try the real destination again from there
    local hop = action.dest
    if self.route.nav and type(self.route.nav.snap) == 'function' then
      hop = self.route.nav.snap(hop) or hop
    end
    self:log(('Retrying: sidestepping to %s and re-pathing'):format(at(hop)), 'info')
    rec.mode = 'route'
    rec.hop = true
    self.route:setTarget(hop, { arriveTolerance = rec.arrive })
    local status = self.route:update(here, now)
    if status.status == 'moving' then return true end
    return self:_recover(status.status, here, now, depth)
  end

  --- One frame of the straight-line stage.
  function Executor:_recoveryStep(here, now)
    local rec = self.rec
    local tolerance = rec.arrive or (self.cfg.behaviour or {}).arriveTolerance or 96
    local gap = util.distance(here, rec.dest)
    if gap and gap <= tolerance then
      self:_cancelMove()
      self:pop()
      return
    end

    if not rec.lastPos or (util.distance(rec.lastPos, here) or 0) > 8 then
      rec.lastPos = util.copy(here)
      rec.lastMoveAt = now
    end
    local stalled = (now - (rec.lastMoveAt or now)) > rec.retry.cfg.straightStallSeconds
    if stalled or now >= (rec.untilT or 0) then
      self:_releaseControls()
      local ok = self:_recover(stalled and 'stuck' or 'timeout', here, now)
      if not ok and not self.rec then self:pop() end
      return
    end
    self:_steerAt(here, rec.dest)
  end

  --- The route spent itself on a sidestep hop: carry on to the real destination.
  function Executor:_afterHop(here, now)
    local rec = self.rec
    rec.hop = false
    self.route:setTarget(rec.dest, { arriveTolerance = rec.arrive })
    local status = self.route:update(here, now)
    if status.status == 'moving' then return true end
    if status.status == 'arrived' then return false end
    return self:_recover(status.status, here, now)
  end
end

return M
