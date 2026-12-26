-- scripts/idle/combatMove.lua
-- How the character MOVES and SWINGS in a fight: strafe, kite, and a real attack cadence. PURE.
--
-- WHY A CADENCE. `controls.use` is sticky: it is the Use button, held until changed. In
-- Morrowind a melee attack is CHARGED while the button is held and lands on RELEASE, so holding
-- it forever (what a single `controls.use = Chop` did) is one endless wind-up that never swings.
-- A real swing is: hold for a wind-up, release, recover, repeat.
--
-- WHY MOVEMENT. Standing toe to toe trading blows is how a weak character dies. Circling at
-- reach lets the character stay in range while the target keeps having to turn, and stepping
-- back right after a swing takes the reply on the move.
--
-- Per tick: `M.step(state, dt, input, cfg)` -> `{ movement, side, use, face, event, mode }`
--   movement  -1 (back) .. 1 (forward)    side  -1 .. 1 (sign = circling direction)
--   use       hold the attack control this tick   face  keep the aim on the target
--   event     'swing' (released this tick) | 'kite' (began a step back) | 'flip' (strafe reversed)
--             | 'retreat' (low health: backing off) | 'recover' (low fatigue: backing off) | nil

local rngMod = require('scripts.idle.rng')

local M = {}

M.DEFAULTS = {
  windup = 0.45,           -- seconds the attack control is held (the charge)
  recover = 0.35,          -- seconds released after a swing before the next one
  pauseMin = 0.6, pauseMax = 1.4,  -- circling time between swings
  hitDelay = 0.45,         -- release -> the blow actually lands (animation); stay put until then
  band = 10,               -- swing from at most reach + band (live: swings from 160 at reach 128 all missed)
  minRangeFraction = 0.6,  -- closer than reach * this: back off
  flipMin = 1.5, flipMax = 3.0,
  tiredBelow = 0.35,       -- fatigue fraction under which we stop swinging and back off to recover
  recoveredAbove = 0.6,    -- ...until fatigue is back above this (hysteresis, so it does not flap)
  faceTolerance = 0.5,     -- radians off-target beyond which we do not swing
  -- per stance: how long to step back after a swing, and the health fraction to back off at
  stance = {
    cautious = { kite = 0.8, retreatHealth = 0.60 },
    normal   = { kite = 0.5, retreatHealth = 0.35 },
    bold     = { kite = 0.25, retreatHealth = 0.20 },
  },
}

local function merged(cfg)
  local out = {}
  for k, v in pairs(M.DEFAULTS) do out[k] = v end
  for k, v in pairs(cfg or {}) do out[k] = v end
  return out
end

--- @param seed any  rng seed (scripts/idle/rng.lua)
function M.new(seed)
  return {
    rng = rngMod.new(seed or 1),
    side = 1,
    flipAt = nil,
    phase = 'ready',     -- ready | windup | recover
    phaseUntil = 0,
    kiteUntil = 0,
    clock = 0,
  }
end

local function dist2d(a, b)
  local dx, dy = (b.x or 0) - (a.x or 0), (b.y or 0) - (a.y or 0)
  return math.sqrt(dx * dx + dy * dy)
end

--- @param state table from M.new
--- @param dt number seconds since the last tick
--- @param input { position, target, reach, healthFraction?, stance?, yawDelta? }
function M.step(state, dt, input, cfg)
  cfg = merged(cfg)
  state.clock = state.clock + math.max(dt or 0, 0)
  local now = state.clock
  local out = { movement = 0, side = 0, use = false, face = true, mode = 'circle' }

  local reach = input.reach or 140
  local distance = dist2d(input.position, input.target)
  local preset = cfg.stance[input.stance or 'normal'] or cfg.stance.normal
  local healthFraction = input.healthFraction or 1
  local facing = math.abs(input.yawDelta or 0) <= cfg.faceTolerance

  -- strafe direction: reverse every 1.5-3 s so the pattern is not a metronome
  if not state.flipAt then state.flipAt = now + state.rng:uniform(cfg.flipMin, cfg.flipMax) end
  if now >= state.flipAt then
    state.side = -state.side
    state.flipAt = now + state.rng:uniform(cfg.flipMin, cfg.flipMax)
    out.event = 'flip'
    out.flipped = true
  end

  -- badly hurt (per stance): back away and stop swinging; the guardian/flee goals decide the rest
  if healthFraction < preset.retreatHealth and distance < reach * 3 then
    out.mode = 'retreat'
    out.movement = -1
    out.side = state.side * 0.5
    out.use = false
    state.phase, state.phaseUntil = 'ready', 0
    out.event = out.event or 'retreat'
    return out
  end

  -- exhausted: swinging at low fatigue misses (hit chance scales with 0.75 + 0.5 * fatigue/max,
  -- scripts/idle/hitChance.lua), so step back and let it recover instead of flailing
  local fatigueFraction = input.fatigueFraction
  if type(fatigueFraction) == 'number' then
    if fatigueFraction < cfg.tiredBelow then state.tired = true
    elseif fatigueFraction > cfg.recoveredAbove then state.tired = false end
    if state.tired and distance < reach * 3 then
      out.mode = 'recover'
      out.movement = -1
      out.side = state.side * 0.5
      out.use = false
      state.phase, state.phaseUntil = 'ready', 0
      out.event = out.event or 'recover'
      return out
    end
  end

  -- out of range: close in (no circling, no swinging)
  if distance > reach + cfg.band + 25 then
    out.mode = 'approach'
    out.movement = 1
    out.use = false
    state.phase, state.phaseUntil = 'ready', 0
    return out
  end

  -- the attack cadence: hold to charge, release to land, recover
  if state.phase == 'ready' then
    if distance <= reach + cfg.band and distance >= reach * cfg.minRangeFraction and facing
        and now >= (state.nextSwingAt or 0) then
      state.phase, state.phaseUntil = 'windup', now + cfg.windup
    end
  end
  if state.phase == 'windup' then
    if now < state.phaseUntil then
      out.use = true
    else
      state.phase, state.phaseUntil = 'recover', now + cfg.recover
      out.use = false
      out.event = 'swing'
      out.swung = true
      state.kiteFrom = now + cfg.hitDelay
      state.kiteUntil = state.kiteFrom + preset.kite
      state.kiteAnnounced = false
      -- then circle for a moment before the next one, so it reads as fencing, not a metronome
      state.nextSwingAt = state.kiteUntil + state.rng:uniform(cfg.pauseMin, cfg.pauseMax)
    end
  elseif state.phase == 'recover' then
    out.use = false
    if now >= state.phaseUntil then state.phase = 'ready' end
  end

  -- movement. Planted while charging and until the blow lands (backing off at release makes the
  -- hit frame find nothing in front of it -- measured live: every swing missed). Then step back.
  if state.phase == 'windup' or (state.kiteFrom and now < state.kiteFrom) then
    out.mode = 'swing'
    out.movement = (distance > reach + cfg.band) and 0.4 or 0
    out.side = 0
  elseif state.kiteFrom and now >= state.kiteFrom and now < state.kiteUntil then
    out.mode = 'kite'
    out.movement = -1
    out.side = state.side * 0.4
    if not state.kiteAnnounced then state.kiteAnnounced = true; out.kiteStarted = true end
  elseif distance < reach * cfg.minRangeFraction then
    out.mode = 'kite'
    out.movement = -1
    out.side = state.side * 0.4
  else
    out.side = state.side
    local ideal = reach * 0.8
    if distance > ideal + 20 then out.movement = 0.5
    elseif distance < ideal - 30 then out.movement = -0.4 end
  end
  return out
end

return M
