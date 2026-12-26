-- tests/spec/combatMove_spec.lua
-- Swing cadence, circle-strafe and kite: scripts/idle/combatMove.lua.
describe('idle.combatMove', function()
  local combatMove = require('scripts.idle.combatMove')

  local me = { x = 0, y = 0, z = 0 }
  local function there(d) return { x = 0, y = d, z = 0 } end
  local function input(d, extra)
    local i = { position = me, target = there(d), reach = 140, healthFraction = 1, stance = 'normal', yawDelta = 0 }
    for k, v in pairs(extra or {}) do i[k] = v end
    return i
  end
  --- run for `seconds` at 20 Hz; returns the list of outputs
  local function run(state, seconds, make)
    local outs = {}
    for _ = 1, math.floor(seconds * 20) do outs[#outs + 1] = combatMove.step(state, 0.05, make()) end
    return outs
  end
  local function count(outs, event)
    local n = 0
    for _, o in ipairs(outs) do if o.event == event or (event == 'flip' and o.flipped) or (event == 'swing' and o.swung) then n = n + 1 end end
    return n
  end

  it('closes in when out of range, without swinging', function()
    local out = combatMove.step(combatMove.new(1), 0.05, input(600))
    assert.equals('approach', out.mode)
    assert.equals(1, out.movement)
    assert.is_false(out.use)
  end)

  it('holds then RELEASES the attack: a swing event, not an endless press', function()
    local outs = run(combatMove.new(1), 9, function() return input(125) end)
    assert.is_true(count(outs, 'swing') >= 3, 'swings: ' .. count(outs, 'swing'))
    local held, released = 0, 0
    for _, o in ipairs(outs) do if o.use then held = held + 1 else released = released + 1 end end
    assert.is_true(held > 0 and released > 0)
  end)

  it('does not swing while facing away', function()
    local outs = run(combatMove.new(1), 2, function() return input(125, { yawDelta = 2.0 }) end)
    assert.equals(0, count(outs, 'swing'))
  end)

  it('circles: strafes at reach and reverses direction', function()
    local state = combatMove.new(3)
    local outs = run(state, 12, function() return input(125) end)
    local left, right = false, false
    for _, o in ipairs(outs) do
      if o.side > 0.5 then right = true elseif o.side < -0.5 then left = true end
    end
    assert.is_true(left and right, 'circles both ways')
    assert.is_true(count(outs, 'flip') >= 3)
  end)

  it('flip interval is 1.5 to 3 seconds', function()
    local state = combatMove.new(5)
    local last, gaps = nil, {}
    for tick = 1, 400 do
      local o = combatMove.step(state, 0.05, input(125))
      if o.flipped then
        local t = tick * 0.05
        if last then gaps[#gaps + 1] = t - last end
        last = t
      end
    end
    assert.is_true(#gaps >= 4)
    for _, g in ipairs(gaps) do assert.is_true(g >= 1.45 and g <= 3.1, 'gap ' .. g) end
  end)

  it('steps back (kites) right after a swing', function()
    local state = combatMove.new(1)
    local backed = false
    local swung = false
    for _ = 1, 80 do
      local o = combatMove.step(state, 0.05, input(125))
      if o.swung then swung = true end
      if swung and o.movement < 0 then backed = true end
    end
    assert.is_true(backed)
  end)

  it('backs off when something is inside minimal range', function()
    local out = combatMove.step(combatMove.new(1), 0.05, input(40))
    assert.is_true(out.movement < 0)
  end)

  it('retreats and stops swinging when health is under the stance threshold', function()
    local out = combatMove.step(combatMove.new(1), 0.05, input(125, { healthFraction = 0.3, stance = 'cautious' }))
    assert.equals('retreat', out.mode)
    assert.is_true(out.movement < 0)
    assert.is_false(out.use)
  end)

  it('a bold character keeps fighting at the health a cautious one runs at', function()
    local bold = combatMove.step(combatMove.new(1), 0.05, input(125, { healthFraction = 0.3, stance = 'bold' }))
    local cautious = combatMove.step(combatMove.new(1), 0.05, input(125, { healthFraction = 0.3, stance = 'cautious' }))
    assert.not_equals('retreat', bold.mode)
    assert.equals('retreat', cautious.mode)
  end)

  it('is deterministic for a seed', function()
    local a, b = combatMove.new(9), combatMove.new(9)
    for _ = 1, 200 do
      local x, y = combatMove.step(a, 0.05, input(125)), combatMove.step(b, 0.05, input(125))
      assert.equals(x.side, y.side)
    end
  end)
end)

describe('combatMove fatigue recovery', function()
  local combatMove = require('scripts.idle.combatMove')
  local function input(fatigue)
    return { position = { x = 0, y = 0, z = 0 }, target = { x = 100, y = 0, z = 0 }, reach = 128,
      fatigueFraction = fatigue, yawDelta = 0 }
  end
  it('backs off and does not swing when exhausted, until it has recovered', function()
    local st = combatMove.new(1)
    local out = combatMove.step(st, 0.1, input(0.2))
    assert.equals('recover', out.mode)
    assert.is_false(out.use)
    assert.is_true(out.movement < 0)
    -- still tired at 0.5 (hysteresis)
    assert.equals('recover', combatMove.step(st, 0.1, input(0.5)).mode)
    -- recovered
    assert.is_true(combatMove.step(st, 0.1, input(0.9)).mode ~= 'recover')
  end)
  it('ignores fatigue when it is not known', function()
    local st = combatMove.new(1)
    assert.is_true(combatMove.step(st, 0.1, input(nil)).mode ~= 'recover')
  end)
end)
