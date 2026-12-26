-- tests/spec/survivalWire_spec.lua
-- The survival module wired in: state builder (pure), the director, and the engine drive.
describe('survival wiring', function()
  local survivalState = require('scripts.idle.survivalState')
  local mocks = require('tests.mocks.openmw')
  local executorMod = require('scripts.runtime.executor')
  local observer = require('scripts.runtime.observer')
  local directorMod = require('scripts.idle.director')
  local configMod = require('scripts.idle.config')
  local cfg = configMod.new()

  local potion = { id = 'p_restore_health_s', name = 'Standard Restore Health', count = 1, kind = 'potion' }

  describe('survivalState', function()
    it('measures how fast health is falling', function()
      local state = survivalState.new()
      survivalState.decide(state, { healthFraction = 0.9 }, {}, 0)
      survivalState.decide(state, { healthFraction = 0.7 }, {}, 2)
      local drop = survivalState.dropPerSecond(state, 2)
      assert.is_true(drop > 0.09 and drop < 0.11)
    end)

    it('drinks when hurt, then respects the cooldown', function()
      local state = survivalState.new()
      local snapshot = { player = { inventory = { potion } }, world = { danger = 0.5 } }
      local first = survivalState.decide(state, { healthFraction = 0.3 }, snapshot, 10)
      assert.equals('potion', first.action)
      assert.is_nil(survivalState.decide(state, { healthFraction = 0.3 }, snapshot, 11))
    end)

    it('does nothing when well', function()
      local state = survivalState.new()
      assert.is_nil(survivalState.decide(state, { healthFraction = 0.95 },
        { player = { inventory = { potion } } }, 5))
    end)
  end)

  describe('observer.readSpells', function()
    it('reads known spell ids, sorted', function()
      local env = mocks.install({ spells = { { id = 'b spell' }, { id = 'a spell' } } })
      local list = observer.readSpells(env, env.self.object or env.self)
      mocks.uninstall()
      assert.equals(2, #list)
      assert.equals('a spell', list[1].id)
    end)
  end)

  describe('director', function()
    it('puts a survival command first when dying with a potion', function()
      local director = directorMod.new(cfg, { classId = 'warrior' })
      local snapshot = {
        player = { level = 5, health = { current = 20, base = 100 }, magicka = { current = 10, base = 10 },
                   fatigue = { current = 50, base = 50 }, inventory = { potion }, skills = {}, attributes = {},
                   position = { x = 0, y = 0, z = 0 } },
        world = { danger = 0.6, threat = true, enemies_nearby = {} },
        time = {},
      }
      local result = director:tick(1, snapshot)
      assert.equals('survival', result.commands[1].type)
      assert.equals('potion', result.commands[1].action)
    end)
  end)

  describe('executor drive', function()
    it('sends UseItem for a potion in the pack', function()
      local env = mocks.install({ inventory = { { id = 'p_restore_health_s', count = 1 } } })
      local ex = executorMod.new(env, cfg, {})
      ex:submit({ { type = 'survival', action = 'potion', id = 'p_restore_health_s' } })
      ex:update(0.1, 0)
      local found
      for _, event in ipairs(env._globalEvents or {}) do
        if event.name == 'UseItem' then found = event.data end
      end
      mocks.uninstall()
      assert.is_not_nil(found)
      assert.equals(true, found.force)
    end)

    it('sets health to a fraction for the hurt fixture', function()
      local env = mocks.install({ health = { current = 100, base = 100 } })
      local ex = executorMod.new(env, cfg, {})
      local ok = ex:setHealthFraction(0.2)
      local current = env.types.Actor.stats.dynamic.health(env.self).current
      mocks.uninstall()
      assert.is_true(ok)
      assert.equals(20, current)
    end)

    it('reports, not crashes, when a spell cannot be applied', function()
      local env = mocks.install({})
      local ex = executorMod.new(env, cfg, {})
      ex:submit({ { type = 'survival', action = 'intervention', id = 'almsivi intervention' } })
      ex:update(0.1, 0)
      mocks.uninstall()
      assert.equals(0, ex.applied.survival or 0)
    end)
  end)
end)

describe('dev verbs for live tests', function()
  local uiReport = require('scripts.idle.uiReport')
  it('parses hurt and appcmd, keeping the json case', function()
    assert.equals('hurt', uiReport.parseCommand('hurt 0.3').verb)
    local c = uiReport.parseCommand('appcmd {"command":"topic","topic":"Background"}')
    assert.equals('appcmd', c.verb)
    assert.equals('{"command":"topic","topic":"Background"}', c.text)
  end)
end)

describe('hopeless fights', function()
  local chaseCap = require('scripts.idle.chaseCap')
  it('bans an unhittable target, but not when it is close (self-defence)', function()
    local state = chaseCap.new()
    chaseCap.banHopeless(state, 'rat1', 10, 'skill 5')
    local world = { nearest = { enemy = { id = 'rat1', name = 'rat', distance = 900 } },
                    enemies = { { id = 'rat1', name = 'rat', distance = 900 } } }
    chaseCap.apply(state, world, false, 20)
    assert.is_nil(world.nearest.enemy)
    local near = { nearest = { enemy = { id = 'rat1', name = 'rat', distance = 100 } },
                   enemies = { { id = 'rat1', name = 'rat', distance = 100 } } }
    chaseCap.apply(state, near, false, 20)
    assert.is_not_nil(near.nearest.enemy)
  end)
end)
