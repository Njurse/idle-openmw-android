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

describe('fight scoring near a hostile', function()
  local goalScoring = require('scripts.idle.goalScoring')
  local statCrunch = require('scripts.idle.statCrunch')
  local classes = require('tests.fixtures.classes')
  local states = require('tests.fixtures.states')
  local cfg = require('scripts.idle.config').new()

  local function rank(danger, distance)
    local view = statCrunch.compute(states.warrior({}), classes.warrior)
    local world = { opportunities = {}, enemies = 18, danger = danger,
      nearest = { enemy = { distance = distance } } }
    return goalScoring.rank(view, nil, world, cfg)
  end
  local function row(rows, id)
    for _, r in ipairs(rows) do if r.id == id then return r end end
  end

  it('is not charged for danger below the engage threshold (it used to go negative)', function()
    local rows = rank(cfg.thresholds.dangerEngage - 0.05, 60)
    assert.is_true(row(rows, 'fight').score > 0, 'score ' .. row(rows, 'fight').score)
    assert.is_true(row(rows, 'fight').score > row(rows, 'talk').score)
  end)

  it('is still penalised above the threshold, so a real danger is not engaged', function()
    local low = row(rank(cfg.thresholds.dangerEngage - 0.05, 60), 'fight').score
    local high = row(rank(cfg.thresholds.dangerEngage + 0.3, 60), 'fight').score
    assert.is_true(high < low)
  end)
end)

describe('goalCommit.guardTalk', function()
  local goalCommit = require('scripts.idle.goalCommit')
  local ranked = {
    { id = 'talk', need = 0.5, score = 0.02 },
    { id = 'fight', need = 1, score = 0.01 },
    { id = 'explore', need = 0.4, score = 0.005 },
    { id = 'idle', need = 0.05, score = 0.003 },
  }
  local calm = { nearest = {} }
  local hostile = { nearest = { enemy = { distance = 200 } } }
  local function talk(state, world, now) return (goalCommit.guardTalk(state, 'talk', {}, ranked, world, now)) end

  it('lets talk through when nothing is wrong', function()
    assert.equals('talk', talk(goalCommit.new(), calm, 0))
  end)

  it('swaps talk for fight with a hostile in reach', function()
    assert.equals('fight', talk(goalCommit.new(), hostile, 0))
  end)

  it('swaps talk away while taking damage, then lets it back', function()
    local s = goalCommit.new()
    goalCommit.observeDamage(s, 1.0, 0)
    goalCommit.observeDamage(s, 0.8, 1)
    assert.equals('fight', talk(s, calm, 2))
    assert.equals('talk', talk(s, calm, 1 + goalCommit.COMBAT_HOLD + 1))
  end)

  it('does not reopen a dialogue during the cooldown, picking something that can act', function()
    local s = goalCommit.new()
    goalCommit.noteTalkDone(s, 10)
    local noFight = { ranked[1], ranked[3], ranked[4] }
    assert.equals('explore', (goalCommit.guardTalk(s, 'talk', {}, noFight, calm, 20)))
    assert.equals('talk', talk(s, calm, 10 + goalCommit.TALK_COOLDOWN + 1))
  end)

  it('leaves other goals alone', function()
    assert.equals('rest', (goalCommit.guardTalk(goalCommit.new(), 'rest', {}, ranked, hostile, 0)))
  end)
end)

describe('goalCommit talk backoff', function()
  local goalCommit = require('scripts.idle.goalCommit')
  it('waits longer each time a dialogue closes again soon after the last', function()
    local s = goalCommit.new()
    goalCommit.noteTalkDone(s, 100)
    assert.equals(100 + 90, s.talkCooldownUntil)
    goalCommit.noteTalkDone(s, 300)
    assert.equals(300 + 300, s.talkCooldownUntil)
    goalCommit.noteTalkDone(s, 700)
    assert.equals(700 + 900, s.talkCooldownUntil)
    goalCommit.noteTalkDone(s, 1700)
    assert.equals(1700 + 900, s.talkCooldownUntil)   -- the ladder tops out
  end)

  it('starts over after a long quiet spell', function()
    local s = goalCommit.new()
    goalCommit.noteTalkDone(s, 0)
    goalCommit.noteTalkDone(s, 100)
    goalCommit.noteTalkDone(s, 5000)
    assert.equals(5000 + 90, s.talkCooldownUntil)
  end)

  it('holds the quest goal back during the cooldown like talk', function()
    local s = goalCommit.new()
    goalCommit.noteTalkDone(s, 0)
    local ranked = { { id = 'quest', need = 1, score = 0.5 }, { id = 'explore', need = 1, score = 0.1 } }
    assert.equals('explore', (goalCommit.guardTalk(s, 'quest', ranked[1], ranked, {}, 10)))
    assert.equals('quest', (goalCommit.guardTalk(s, 'quest', ranked[1], ranked, {}, 500)))
  end)
end)
