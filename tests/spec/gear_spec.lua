describe('idle.gear', function()
  local gear = require('scripts.idle.gear')
  local classes = require('tests.fixtures.classes')
  local states = require('tests.fixtures.states')
  local directorMod = require('scripts.idle.director')
  local mocks = require('tests.mocks.openmw')
  local executorMod = require('scripts.runtime.executor')
  local configMod = require('scripts.idle.config')
  local observer = require('scripts.runtime.observer')

  local function sword(id, damage, equipped)
    return { id = id, kind = 'weapon', typeName = 'LongBladeOneHand', equipSlot = 'CarriedRight',
             damage = damage, equipped = equipped or false, value = 50 }
  end
  local function plate(id, armor, equipped)
    return { id = id, kind = 'armor', typeName = 'Cuirass', equipSlot = 'Cuirass',
             armor = armor, equipped = equipped or false, value = 50 }
  end
  local skills = states.skills({ longblade = 60, axe = 10 })

  it('upgrades a clearly better weapon and armor piece', function()
    local plan = gear.plan({ sword('iron', 10, true), sword('steel', 20), plate('cuirass', 30) }, skills)
    assert.equals(#plan, 2)
    -- sorted by slot name, so the plan is the same on every run
    assert.equals(plan[1].slot, 'CarriedRight')
    assert.equals(plan[1].id, 'steel')
    assert.equals(plan[1].replaces, 'iron')
    assert.equals(plan[2].id, 'cuirass')
  end)

  it('leaves a marginal upgrade alone', function()
    assert.equals(#gear.plan({ sword('iron', 20, true), sword('steel', 21) }, skills), 0)
  end)

  it('weighs damage by skill with that weapon type', function()
    local axe = { id = 'axe', kind = 'weapon', typeName = 'AxeOneHand', equipSlot = 'CarriedRight', damage = 14 }
    local plan = gear.plan({ sword('blade', 12, true), axe }, skills)   -- axe skill 10 -> not worth it
    assert.equals(#plan, 0)
  end)

  it('ignores bows, ammunition and unslotted items', function()
    local bow = { id = 'bow', kind = 'weapon', typeName = 'MarksmanBow', equipSlot = 'CarriedRight', damage = 99 }
    local junk = { id = 'rock', kind = 'misc', value = 1 }
    assert.equals(#gear.plan({ bow, junk }, skills), 0)
  end)

  it('fills an empty slot, and is deterministic on ties', function()
    local plan = gear.plan({ plate('b', 10), plate('a', 10) }, skills)
    assert.equals(#plan, 1)
    assert.equals(plan[1].id, 'a')
  end)

  it('falls back to value when a record lists no figures', function()
    local plan = gear.plan({ { id = 'mystery', kind = 'armor', typeName = 'Helmet', equipSlot = 'Helmet', value = 400 } }, skills)
    assert.equals(#plan, 1)
  end)

  it('turns a better carried item into a gear goal with an equip command', function()
    local d = directorMod.new({ classDef = classes.warrior })
    local p = states.warrior()
    p.inventory = { sword('iron', 10, true), sword('steel', 30) }
    p.skills = states.skills({ longblade = 60 })
    d:tick(1, { player = p, world = { opportunities = {}, nearest = {}, entities = {} } })
    assert.equals(d.view.gearPlan[1].id, 'steel')
    local cmds = directorMod.planCommands('gear', d.view, {}, { player = p }, d.cfg, {})
    assert.equals(cmds[1].type, 'equip')
    assert.equals(cmds[1].id, 'steel')
  end)

  describe('what the player puts on', function()
    local function inv(wornId)
      return { sword('iron', 10, wornId == 'iron'), sword('steel', 30, wornId == 'steel') }
    end

    it('pins a slot the player changed, and the picker then leaves it', function()
      local pins = gear.newPins()
      assert.equals(#gear.observePins(pins, inv('iron')), 0)       -- baseline only
      local fresh = gear.observePins(pins, inv('steel'))           -- the player swapped
      assert.equals(fresh[1], 'CarriedRight')
      -- the player now wears the WORSE sword: the picker must not put steel-over-it back
      local plan = gear.plan(inv('iron'), skills, nil, pins.pinned)
      assert.equals(#plan, 0)
    end)

    it('pins a slot the player emptied', function()
      local pins = gear.newPins()
      gear.observePins(pins, inv('iron'))
      assert.equals(gear.observePins(pins, inv(nil))[1], 'CarriedRight')
    end)

    it('does not mistake its own swap for the player', function()
      local pins = gear.newPins()
      gear.observePins(pins, inv('iron'))
      gear.expect(pins, 'CarriedRight', 'steel')
      assert.equals(#gear.observePins(pins, inv('steel')), 0)
      assert.is_nil(pins.pinned.CarriedRight)
    end)

    it('releases a pin on request and keeps pins through a save', function()
      local pins = gear.newPins()
      gear.observePins(pins, inv('iron'))
      gear.observePins(pins, inv('steel'))
      local restored = gear.loadPins(gear.newPins(), gear.serializePins(pins))
      assert.is_true(restored.pinned.CarriedRight)
      gear.unpin(restored, 'CarriedRight')
      assert.equals(#gear.plan(inv('iron'), skills, nil, restored.pinned), 1)
    end)

    it('end to end: the director keeps a player-chosen weapon', function()
      local d = directorMod.new({ classDef = classes.warrior })
      local function snapshot(wornId)
        local p = states.warrior()
        p.inventory = inv(wornId)
        p.skills = states.skills({ longblade = 60 })
        return { player = p, world = { opportunities = {}, nearest = {}, entities = {} } }
      end
      d:tick(1, snapshot('steel'))
      d:tick(1, snapshot('iron'))              -- the player chose the cheaper blade
      assert.is_true(d.gearPins.pinned.CarriedRight)
      assert.equals(#(d.view.gearPlan or {}), 0)
      local d2 = directorMod.new({ classDef = classes.warrior })
      d2:load(d:serialize(0))
      d2:tick(1, snapshot('iron'))
      assert.equals(#(d2.view.gearPlan or {}), 0)
    end)
  end)

  describe('engine side', function()
    local cfg = configMod.new()
    local SPEC = {
      position = { x = 0, y = 0, z = 0 },
      inventory = {
        { id = 'iron', count = 1, class = 'Weapon', recordType = 1, damage = 10, equipped = true },
        { id = 'steel', count = 1, class = 'Weapon', recordType = 1, damage = 30 },
        { id = 'cuirass', count = 1, class = 'Armor', recordType = 1, armor = 40, equipped = true },
      },
    }
    local function withEnv(fn)
      local env = mocks.install(SPEC)
      local ok, err = pcall(fn, env)
      mocks.uninstall()
      if not ok then error(err, 0) end
    end

    it('reads damage and armor figures into the inventory', function()
      withEnv(function(env)
        local byId = {}
        for _, item in ipairs(observer.readInventory(env, env.self.object)) do byId[item.id] = item end
        assert.equals(byId.steel.damage, 30)
        assert.equals(byId.cuirass.armor, 40)
      end)
    end)

    it('swaps one slot without taking the rest of the outfit off', function()
      withEnv(function(env)
        local ex = executorMod.new(env, cfg, {})
        local slots = env.types.Actor.EQUIPMENT_SLOT
        ex:equip('cuirass')
        ex:submit({ { type = 'equip', id = 'steel', slot = 'CarriedRight' } })
        ex:update(0, 0)
        local worn = env._equipmentBySlot()
        assert.equals(worn[slots.CarriedRight], 'steel')
        assert.equals(worn[slots.Cuirass], 'cuirass')
      end)
    end)

    it('does not pin the slot when the fight code draws a weapon by itself', function()
      local env = mocks.install({ position = { x = 0, y = 0, z = 0 },
        inventory = { { id = 'iron', count = 1, class = 'Weapon', recordType = 1, damage = 10 } } })
      local ok, err = pcall(function()
        local ex = executorMod.new(env, cfg, {})
        local d = directorMod.new({ classDef = classes.warrior })
        local function snapshot()
          local p = observer.build(env, {}).player
          return { player = p, world = { opportunities = {}, nearest = {}, entities = {} } }
        end
        d:tick(1, snapshot())                               -- baseline: nothing worn
        assert.is_true(ex:ensureReadyToFight())             -- nothing in hand, so it draws the iron sword
        for slot, id in pairs(ex.autoEquipped or {}) do d:noteAutoEquip(slot, id) end
        d:tick(1, snapshot())
        assert.is_nil(d.gearPins.pinned.CarriedRight)
        -- while a swap the player makes in the same situation is still respected
        env.types.Actor.setEquipment(env.self.object, {})
        d:tick(1, snapshot())
        assert.is_true(d.gearPins.pinned.CarriedRight)
      end)
      mocks.uninstall()
      if not ok then error(err, 0) end
    end)

    it('keeps the weapon in hand when it is time to fight', function()
      withEnv(function(env)
        local ex = executorMod.new(env, cfg, {})
        ex:equip('iron')                      -- the cheaper blade, chosen on purpose
        local _, id = ex:_findWeapon()
        assert.equals(id, 'iron')
      end)
    end)
  end)
end)
