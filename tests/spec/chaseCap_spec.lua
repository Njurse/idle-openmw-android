-- tests/spec/chaseCap_spec.lua
-- Do not chase what cannot be caught: scripts/idle/chaseCap.lua.
describe('idle.chaseCap', function()
  local chaseCap = require('scripts.idle.chaseCap')

  local function world(id, distance)
    local row = { id = id, name = id, distance = distance, position = { x = distance, y = 0, z = 0 } }
    return { enemies = 1, danger = 0.4, enemies_nearby = { row }, nearest = { enemy = row },
      opportunities = { enemy = 1 } }
  end

  it('leaves a near target alone', function()
    local s = chaseCap.new()
    local w = world('rat', 300)
    assert.is_nil(chaseCap.apply(s, w, true, 0))
    assert.equals('rat', w.nearest.enemy.id)
  end)

  it('drops a target farther than the cap while pursuing, and hides it', function()
    local s = chaseCap.new()
    local w = world('crab', chaseCap.FAR_RANGE + 200)
    local why = chaseCap.apply(s, w, true, 10)
    assert.is_true(why ~= nil)
    assert.is_nil(w.nearest.enemy)
    assert.equals(0, w.enemies)
    assert.equals(0, w.danger)   -- nothing left to flee from either
  end)

  it('does not ban a far enemy that we are not pursuing', function()
    local s = chaseCap.new()
    local w = world('crab', chaseCap.FAR_RANGE + 200)
    assert.is_nil(chaseCap.apply(s, w, false, 10))
    assert.equals('crab', w.nearest.enemy.id)
  end)

  it('drops a target the gap to which has not closed for the stall time', function()
    local s = chaseCap.new()
    assert.is_nil(chaseCap.apply(s, world('mudcrab', 900), true, 0))
    assert.is_nil(chaseCap.apply(s, world('mudcrab', 880), true, 3))   -- 20 units: not progress
    local why = chaseCap.apply(s, world('mudcrab', 890), true, chaseCap.STALL_SECONDS)
    assert.is_true(why ~= nil)
  end)

  it('real progress restarts the stall clock', function()
    local s = chaseCap.new()
    chaseCap.apply(s, world('mudcrab', 900), true, 0)
    chaseCap.apply(s, world('mudcrab', 700), true, 5)    -- closed 200: progress
    assert.is_nil(chaseCap.apply(s, world('mudcrab', 690), true, 9))
    assert.is_true(chaseCap.apply(s, world('mudcrab', 690), true, 12) ~= nil)
  end)

  it('standing in melee range is a fight, not a stall', function()
    local s = chaseCap.new()
    for t = 0, 40, 2 do assert.is_nil(chaseCap.apply(s, world('rat', 120), true, t)) end
  end)

  it('keeps the ban for BAN_SECONDS, then forgives', function()
    local s = chaseCap.new()
    chaseCap.apply(s, world('crab', 2000), true, 0)
    local w = world('crab', 900)
    chaseCap.apply(s, w, false, chaseCap.BAN_SECONDS - 1)
    assert.is_nil(w.nearest.enemy)
    local back = world('crab', 900)
    chaseCap.apply(s, back, false, chaseCap.BAN_SECONDS + 1)
    assert.equals('crab', back.nearest.enemy.id)
  end)

  it('a banned enemy that comes to us is fair game again', function()
    local s = chaseCap.new()
    chaseCap.apply(s, world('crab', 2000), true, 0)
    local w = world('crab', chaseCap.NEAR_RANGE - 50)
    chaseCap.apply(s, w, false, 5)
    assert.equals('crab', w.nearest.enemy.id)
  end)

  it('falls back to the next enemy when the nearest is banned', function()
    local s = chaseCap.new()
    chaseCap.apply(s, world('crab', 2000), true, 0)
    local w = world('crab', 900)
    local other = { id = 'rat', name = 'rat', distance = 1000, position = { x = 1, y = 0, z = 0 } }
    w.enemies_nearby[#w.enemies_nearby + 1] = other
    w.enemies = 2
    chaseCap.apply(s, w, false, 5)
    assert.equals('rat', w.nearest.enemy.id)
    assert.equals(1, w.enemies)
  end)
end)
