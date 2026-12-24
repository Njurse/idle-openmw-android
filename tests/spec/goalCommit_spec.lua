-- tests/spec/goalCommit_spec.lua
-- A fight or a walk to town, once started, is held: scripts/idle/goalCommit.lua.
describe('idle.goalCommit', function()
  local goalCommit = require('scripts.idle.goalCommit')
  local townSeek = require('scripts.idle.townSeek')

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

  it('seek_town has no need while a hostile is within reach', function()
    local world = { town = { dest = { x = 1, y = 1, z = 0 } } }
    assert.equals(0.5, townSeek.GOAL.need(nil, world))
    world.nearest = { enemy = { distance = 300 } }
    assert.equals(0, townSeek.GOAL.need(nil, world))
    world.nearest = { enemy = { distance = townSeek.THREAT_RANGE + 500 } }
    assert.equals(0.5, townSeek.GOAL.need(nil, world))
  end)
end)
