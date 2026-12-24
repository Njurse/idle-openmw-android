describe('idle.progression', function()
  local progression = require('scripts.idle.progression')
  local classes = require('tests.fixtures.classes')
  local states = require('tests.fixtures.states')
  local directorMod = require('scripts.idle.director')
  local mocks = require('tests.mocks.openmw')
  local executorMod = require('scripts.runtime.executor')
  local configMod = require('scripts.idle.config')

  local function player(skills, level, attributes)
    return { level = level or 1, skills = states.skills(skills), attributes = states.attributes(attributes or {}) }
  end

  describe('advanceSkill', function()
    it('keeps a fraction as progress', function()
      local base, progress, earned = progression.advanceSkill(40, 0.2, 0.2)
      assert.equals(base, 40)
      expect(progress):toBeCloseTo(0.4, 1e-9)
      assert.is_false(earned)
    end)

    it('rolls a whole point into base', function()
      local base, progress, earned = progression.advanceSkill(40, 0.9, 0.2)
      assert.equals(base, 41)
      expect(progress):toBeCloseTo(0.1, 1e-9)
      assert.is_true(earned)
    end)

    it('stops at the skill cap', function()
      local base, progress = progression.advanceSkill(100, 0.9, 0.5)
      assert.equals(base, 100)
      assert.equals(progress, 0)
    end)
  end)

  describe('observe', function()
    it('counts only class major/minor increases toward the level', function()
      local t = progression.new()
      progression.observe(t, player({ longblade = 50, mercantile = 30 }), classes.warrior)
      progression.observe(t, player({ longblade = 52, mercantile = 31 }), classes.warrior)
      -- longblade is a warrior skill; mercantile is not, but still feeds its attribute
      assert.equals(t.counted, 2)
      assert.equals(t.perAttribute.strength, 2)
      assert.equals(t.perAttribute.personality, 1)
    end)

    it('ignores the first snapshot (it only sets the baseline)', function()
      local t = progression.new()
      assert.equals(progression.observe(t, player({ longblade = 50 }), classes.warrior), 0)
      assert.equals(t.counted, 0)
    end)

    it('resets the books when the level goes up', function()
      local t = progression.new()
      progression.observe(t, player({ longblade = 50 }, 3), classes.warrior)
      progression.observe(t, player({ longblade = 60 }, 3), classes.warrior)
      assert.is_true(progression.isReady(t))
      progression.observe(t, player({ longblade = 60 }, 4), classes.warrior)
      assert.equals(t.counted, 0)
      assert.is_false(progression.isReady(t))
    end)

    it('survives a save and load without double counting', function()
      local t = progression.new()
      progression.observe(t, player({ longblade = 50 }), classes.warrior)
      progression.observe(t, player({ longblade = 54 }), classes.warrior)
      local restored = progression.load(progression.new(), progression.serialize(t))
      assert.equals(restored.counted, 4)
      -- bases are not saved, so the next snapshot only re-baselines
      progression.observe(restored, player({ longblade = 54 }), classes.warrior)
      assert.equals(restored.counted, 4)
    end)
  end)

  describe('planLevelUp', function()
    it('scales the multiplier with the skill increases behind an attribute', function()
      assert.equals(progression.multiplier(0, 'strength'), 1)
      assert.equals(progression.multiplier(1, 'strength'), 2)
      assert.equals(progression.multiplier(5, 'strength'), 3)
      assert.equals(progression.multiplier(8, 'strength'), 4)
      assert.equals(progression.multiplier(10, 'strength'), 5)
      assert.equals(progression.multiplier(10, 'luck'), 1)
    end)

    it('picks the three best-fed attributes, favouring the class on ties', function()
      local t = progression.new()
      t.perAttribute = { strength = 6, endurance = 2, agility = 2 }
      local attrs = states.attributes({ strength = 50, endurance = 50, agility = 50, speed = 50,
        intelligence = 50, willpower = 50, personality = 50, luck = 50 })
      local plan = progression.planLevelUp(t, attrs, classes.warrior)
      assert.equals(#plan, 3)
      assert.equals(plan[1].attribute, 'strength')
      assert.equals(plan[1].gain, 3)
      assert.equals(plan[2].attribute, 'endurance')  -- favoured by warriors, beats agility
      assert.equals(plan[2].gain, 2)
      assert.equals(plan[3].attribute, 'agility')
    end)

    it('never plans past the cap', function()
      local t = progression.new()
      t.perAttribute = { strength = 10 }
      local plan = progression.planLevelUp(t, states.attributes({ strength = 99, luck = 100 }), nil)
      assert.equals(plan[1].attribute, 'strength')
      assert.equals(plan[1].to, 100)
      assert.equals(plan[1].gain, 1)
    end)
  end)

  describe('director integration', function()
    local function snapshotWith(skills, level)
      local p = states.warrior()
      p.level = level or 1
      p.skills = states.skills(skills)
      return { player = p, world = { opportunities = {}, nearest = {}, entities = {} } }
    end

    it('flags a banked level-up and plans it behind a rest', function()
      local d = directorMod.new({ classDef = classes.warrior })
      d:tick(1, snapshotWith({ longblade = 40 }))
      local out = d:tick(1, snapshotWith({ longblade = 50 }))
      assert.is_true(d.view.levelUpReady)
      assert.is_true(d.view.readyToLevel)
      assert.is_true(#d.levelUpPlan > 0)
      local cmds = directorMod.planCommands('rest', d.view, {}, snapshotWith({ longblade = 50 }),
        d.cfg, { classDef = classes.warrior, levelUp = d.levelUpPlan })
      assert.equals(cmds[#cmds].type, 'levelUp')
      assert.is_not_nil(out)
    end)

    it('does not plan a level-up before ten increases', function()
      local d = directorMod.new({ classDef = classes.warrior })
      d:tick(1, snapshotWith({ longblade = 40 }))
      d:tick(1, snapshotWith({ longblade = 43 }))
      assert.is_false(d.view.levelUpReady)
      assert.is_nil(d.levelUpPlan)
    end)

    it('does not nag for another sleep right after sending a level-up', function()
      local d = directorMod.new({ classDef = classes.warrior })
      d:tick(1, snapshotWith({ longblade = 40 }))
      d:tick(1, snapshotWith({ longblade = 50 }))
      d.levelUpRetryAt = d.time + 600      -- what sending a levelUp command records
      d:tick(1, snapshotWith({ longblade = 50 }))
      assert.is_false(d.view.levelUpReady)
      d:tick(700, snapshotWith({ longblade = 50 }))
      assert.is_true(d.view.levelUpReady)
    end)

    it('persists counters through serialize and load', function()
      local d = directorMod.new({ classDef = classes.warrior })
      d:tick(1, snapshotWith({ longblade = 40 }))
      d:tick(1, snapshotWith({ longblade = 46 }))
      local d2 = directorMod.new({ classDef = classes.warrior })
      d2:load(d:serialize(0))
      assert.equals(d2.progress.counted, 6)
    end)
  end)

  describe('executor', function()
    local cfg = configMod.new()
    local SPEC = {
      level = 2, gold = 300, position = { x = 0, y = 0, z = 0 },
      skills = { armorer = { base = 41, progress = 0.9 } },
      attributes = { strength = 50, endurance = 50 },
    }
    local function withEnv(fn)
      local env = mocks.install(SPEC)
      local ok, err = pcall(fn, env)
      mocks.uninstall()
      if not ok then error(err, 0) end
    end

    it('turns a full training bar into a skill point', function()
      withEnv(function(env)
        local ex = executorMod.new(env, cfg, {})
        ex:submit({ { type = 'train', skill = 'armorer' } })
        ex:update(0, 0)
        local skill = env.types.NPC.stats.skills.armorer(env.self.object)
        assert.equals(skill.base, 42)
        assert.is_true(skill.progress < 0.5)
      end)
    end)

    it('applies a level-up: raises attributes and the level', function()
      withEnv(function(env)
        local ex = executorMod.new(env, cfg, {})
        ex:submit({ { type = 'levelUp', plan = {
          { attribute = 'strength', gain = 3, from = 50, to = 53 },
          { attribute = 'endurance', gain = 2, from = 50, to = 52 },
        } } })
        ex:update(0, 0)
        local attrs = env.types.NPC.stats.attributes
        assert.equals(attrs.strength(env.self.object).base, 53)
        assert.equals(attrs.endurance(env.self.object).base, 52)
        assert.equals(env.types.Actor.stats.level(env.self.object).current, 3)
        assert.equals(ex.applied.levelUps, 1)
      end)
    end)

    it('only advises when simulateActions is off', function()
      local advisory = configMod.new({ behaviour = { simulateActions = false } })
      withEnv(function(env)
        local ex = executorMod.new(env, advisory, {})
        ex:submit({ { type = 'levelUp', plan = { { attribute = 'strength', gain = 1, to = 51 } } } })
        ex:update(0, 0)
        assert.equals(env.types.Actor.stats.level(env.self.object).current, 2)
      end)
    end)
  end)
end)
