describe('idle.hitChance', function()
  local hc = require('scripts.idle.hitChance')

  it('is skill plus a little agility and luck at full fatigue', function()
    local p = hc.expected({ skill = 50, agility = 50, luck = 50, fatigue = 100, fatigueMax = 100 })
    -- (50 + 10 + 5) * 1.25
    assert.is_true(math.abs(p - 81.25) < 0.01)
  end)

  it('falls with fatigue and with a nimble target', function()
    local rested = hc.expected({ skill = 40, agility = 40, luck = 40, fatigue = 100, fatigueMax = 100 })
    local tired = hc.expected({ skill = 40, agility = 40, luck = 40, fatigue = 0, fatigueMax = 100 })
    local nimble = hc.expected({ skill = 40, agility = 40, luck = 40, fatigue = 100, fatigueMax = 100, targetAgility = 80 })
    assert.is_true(tired < rested)
    assert.is_true(nimble < rested)
  end)

  it('is clamped to 0..100', function()
    assert.equals(100, hc.expected({ skill = 500, fatigue = 1, fatigueMax = 1 }))
    assert.equals(0, hc.expected({ skill = 0, targetAgility = 500 }))
  end)
end)
