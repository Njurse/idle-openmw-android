-- tests/spec/stance_spec.lua
-- Risk stance presets -- scripts/idle/stance.lua.
describe('idle.stance', function()
  local stance = require('scripts.idle.stance')
  local config = require('scripts.idle.config')

  it('normal equals the shipped defaults, so choosing it changes nothing', function()
    local cfg = config.new()
    local before = {
      cfg.thresholds.fleeHealthFraction, cfg.thresholds.dangerFlee,
      cfg.thresholds.dangerEngage, cfg.guardian.retreatHealthFraction,
    }
    assert.is_true(stance.apply(cfg, 'normal'))
    local after = {
      cfg.thresholds.fleeHealthFraction, cfg.thresholds.dangerFlee,
      cfg.thresholds.dangerEngage, cfg.guardian.retreatHealthFraction,
    }
    for i = 1, #before do assert.equals(before[i], after[i]) end
  end)

  it('cautious flees earlier and bold later than normal', function()
    local c, n, b = config.new(), config.new(), config.new()
    stance.apply(c, 'cautious'); stance.apply(n, 'normal'); stance.apply(b, 'bold')
    assert.is_true(c.thresholds.fleeHealthFraction > n.thresholds.fleeHealthFraction)
    assert.is_true(n.thresholds.fleeHealthFraction > b.thresholds.fleeHealthFraction)
    assert.is_true(c.thresholds.dangerFlee < n.thresholds.dangerFlee)
    assert.is_true(n.thresholds.dangerFlee < b.thresholds.dangerFlee)
    assert.is_true(c.guardian.retreatHealthFraction > b.guardian.retreatHealthFraction)
  end)

  it('keeps every preset internally consistent', function()
    for _, name in ipairs(stance.NAMES) do
      local p = stance.PRESETS[name]
      assert.is_true(p.dangerEngage < p.dangerFlee, name)
      assert.is_true(p.fleeHealth <= p.retreatHealth, name)
      for _, v in pairs(p) do assert.is_true(v >= 0 and v <= 1, name) end
    end
  end)

  it('records the stance and is case-insensitive', function()
    local cfg = config.new()
    assert.is_true(stance.apply(cfg, 'BOLD'))
    assert.equals('bold', stance.current(cfg))
  end)

  it('rejects an unknown stance without touching the config', function()
    local cfg = config.new()
    local flee = cfg.thresholds.dangerFlee
    local ok, err = stance.apply(cfg, 'reckless')
    assert.is_false(ok)
    assert.is_string(err)
    assert.equals(flee, cfg.thresholds.dangerFlee)
    assert.equals('normal', stance.current(cfg))
  end)

  it('survives a bare table and a nil config', function()
    local cfg = {}
    assert.is_true(stance.apply(cfg, 'cautious'))
    assert.is_false(stance.apply(nil, 'cautious'))
  end)

  it('changes the real verdict: a cautious character flees a threat a bold one engages', function()
    local combat = require('scripts.idle.combat')
    local sc = require('scripts.idle.statCrunch')
    local fixtures = require('tests.fixtures.states')
    local classes = require('tests.fixtures.classes')
    local cap = sc.compute(fixtures.warrior(), classes.warrior).capability
    local cautious, bold = config.new(), config.new()
    stance.apply(cautious, 'cautious'); stance.apply(bold, 'bold')
    local found = false
    for level = 1, 40 do
      local enemies = { { level = level, distance = 100 } }
      local c = combat.assess(enemies, cap, cautious).verdict
      local b = combat.assess(enemies, cap, bold).verdict
      if c == 'flee' and b ~= 'flee' then found = true end
    end
    assert.is_true(found)
  end)
end)
