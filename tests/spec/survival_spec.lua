-- tests/spec/survival_spec.lua
-- What a Morrowind character does before dying: scripts/idle/survival.lua.
describe('idle.survival', function()
  local survival = require('scripts.idle.survival')

  local function pack(...) return { ... } end
  local potion = { id = 'p_restore_health_s', name = 'Standard Restore Health', count = 2, kind = 'potion' }
  local cheap = { id = 'p_restore_health_b', name = 'Bargain Restore Health', count = 1, kind = 'potion' }

  it('does nothing while healthy and safe', function()
    assert.is_nil(survival.decide({ healthFraction = 0.9, inventory = pack(potion) }))
  end)

  it('drinks the best health potion when hurt', function()
    local d = survival.decide({ healthFraction = 0.4, inventory = pack(cheap, potion) })
    assert.equals('potion', d.action)
    assert.equals('p_restore_health_s', d.id)
  end)

  it('casts a healing spell when it has no potion and the magicka', function()
    local d = survival.decide({ healthFraction = 0.4, magicka = 50, spells = pack({ id = 'healing touch' }) })
    assert.equals('healSpell', d.action)
    assert.is_nil(survival.decide({ healthFraction = 0.4, magicka = 1, spells = pack({ id = 'healing touch' }) }))
  end)

  it('uses intervention only when death is otherwise certain', function()
    local spells = pack({ id = 'almsivi intervention' })
    -- hurt but not dying: no intervention
    assert.is_nil(survival.decide({ healthFraction = 0.4, danger = 0.5, spells = spells }))
    -- dying fast: yes
    local d = survival.decide({ healthFraction = 0.15, danger = 0.8, dropPerSecond = 0.1, spells = spells })
    assert.equals('intervention', d.action)
    assert.equals('almsivi intervention', d.id)
  end)

  it('never invokes intervention at high health, however fast it just fell', function()
    local d = survival.decide({ healthFraction = 0.69, danger = 0.5, dropPerSecond = 0.4,
      spells = pack({ id = 'almsivi intervention' }) })
    assert.is_nil(d)
  end)

  it('prefers a potion over intervention when one is on hand', function()
    local d = survival.decide({ healthFraction = 0.15, danger = 0.8, dropPerSecond = 0.1,
      inventory = pack(potion), spells = pack({ id = 'divine intervention' }) })
    assert.equals('potion', d.action)
  end)

  it('finds an intervention scroll in the pack', function()
    local d = survival.decide({ healthFraction = 0.1, danger = 1, dropPerSecond = 0.2,
      inventory = pack({ id = 'sc_almsivi_intervention', name = 'Scroll of Almsivi Intervention', count = 1 }) })
    assert.equals('intervention', d.action)
  end)

  it('runs when certain death and nothing can save it', function()
    local d = survival.decide({ healthFraction = 0.1, danger = 1, dropPerSecond = 0.2 })
    assert.equals('flee', d.action)
    assert.equals(0, #survival.commands(d))
  end)

  it('respects the cooldown between actions', function()
    local d = survival.decide({ healthFraction = 0.2, inventory = pack(potion), now = 10, lastActionAt = 9 })
    assert.is_nil(d)
    assert.equals('potion', survival.decide({ healthFraction = 0.2, inventory = pack(potion), now = 20, lastActionAt = 9 }).action)
  end)

  it('emits a survival command for the runtime', function()
    local cmds = survival.commands({ action = 'potion', id = 'x', reason = 'r' })
    assert.equals('survival', cmds[1].type)
    assert.equals('potion', cmds[1].action)
  end)
end)
