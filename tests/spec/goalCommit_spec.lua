-- tests/spec/goalCommit_spec.lua
-- A fight or a walk to town, once started, is held: scripts/idle/goalCommit.lua.
describe('idle.goalCommit', function()
  local goalCommit = require('scripts.idle.goalCommit')

  local function rows(...)
    local out = {}
    for _, id in ipairs({ ... }) do out[#out + 1] = { id = id, need = 1, score = 0.1 } end
    return out
  end
  local function pick(state, goal, ranked, now, cfg)
    return (goalCommit.apply(state, goal, { id = goal }, ranked, now, cfg))
  end

  it('holds seek_town for the minimum time against a close rival', function()
    local s, ranked = goalCommit.new(), rows('seek_town', 'fight', 'talk')
    assert.equals('seek_town', pick(s, 'seek_town', ranked, 0))
    assert.equals('seek_town', pick(s, 'talk', ranked, 2))
    assert.equals('talk', pick(s, 'talk', ranked, 6))
  end)

  it('keeps a fight going while it stays viable, however long', function()
    local s, ranked = goalCommit.new(), rows('fight', 'talk')
    pick(s, 'fight', ranked, 0)
    assert.equals('fight', pick(s, 'talk', ranked, 60))
  end)

  it('drops a held goal the moment it is no longer viable', function()
    local s = goalCommit.new()
    pick(s, 'fight', rows('fight', 'talk'), 0)
    local gone = { { id = 'fight', need = 0, score = 0 }, { id = 'talk', need = 1, score = 0.1 } }
    assert.equals('talk', pick(s, 'talk', gone, 1))
  end)

  it('flee and survive always preempt', function()
    local s, ranked = goalCommit.new(), rows('fight', 'flee', 'survive')
    pick(s, 'fight', ranked, 0)
    assert.equals('flee', pick(s, 'flee', ranked, 1))
    pick(s, 'seek_town', rows('seek_town', 'survive'), 2)
    assert.equals('survive', pick(s, 'survive', rows('seek_town', 'survive'), 3))
  end)

  it('does not hold uncommitted goals, and can be disabled', function()
    local s, ranked = goalCommit.new(), rows('talk', 'explore')
    pick(s, 'talk', ranked, 0)
    assert.equals('explore', pick(s, 'explore', ranked, 1))
    local off = goalCommit.new()
    local cfg = { behaviour = { goalHoldSeconds = 0 } }
    pick(off, 'seek_town', rows('seek_town', 'talk'), 0, cfg)
    assert.equals('talk', pick(off, 'talk', rows('seek_town', 'talk'), 1, cfg))
  end)

  it('prefers a fight the goal wants over a walk to town, only when a hostile is in reach', function()
    local ranked = rows('seek_town', 'fight')
    local near = { nearest = { enemy = { distance = 300 } } }
    local far = { nearest = { enemy = { distance = 5000 } } }
    assert.equals('fight', (goalCommit.preferFight('seek_town', {}, ranked, near)))
    assert.equals('seek_town', (goalCommit.preferFight('seek_town', {}, ranked, far)))
    assert.equals('seek_town', (goalCommit.preferFight('seek_town', {}, rows('seek_town'), near)),
      'if fight declines the enemy, keep walking rather than idle')
  end)

  describe('arrival notification', function()
    local directorMod = require('scripts.idle.director')
    local classes = require('tests.fixtures.classes')
    local states = require('tests.fixtures.states')
    it('says "Arrived in <town>" once when the cell changes from wilderness to a town', function()
      local d = directorMod.new({ classDef = classes.warrior })
      local function tick(cell)
        d:tick(1, { player = states.warrior({ cell = cell }), world = { opportunities = {} } })
      end
      tick({ isExterior = true })
      tick({ name = 'Pelagiad', isExterior = true })
      tick({ name = 'Pelagiad', isExterior = true })
      local titles, count = {}, 0
      for _, n in ipairs(d:drainNotifications()) do
        titles[#titles + 1] = n.title
        if n.title == 'Arrived in Pelagiad' then count = count + 1 end
      end
      assert.equals(1, count, table.concat(titles, ' | '))
    end)
  end)
end)
