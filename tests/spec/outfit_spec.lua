-- tests/spec/outfit_spec.lua
-- Taking things off, and what the director makes of it: a hand-made change is the player's.

describe('runtime.outfit and the app\'s outfit actions', function()
  local mocks = require('tests.mocks.openmw')
  local executorMod = require('scripts.runtime.executor')
  local configMod = require('scripts.idle.config')
  local cfg = configMod.new()

  local SPEC = {
    classId = 'warrior',
    position = { x = 0, y = 0, z = 0 },
    gold = 500,
    inventory = {
      { id = 'cuirass', count = 1, value = 300, weight = 40, class = 'Armor', recordType = 1 },
      { id = 'helm', count = 1, value = 100, weight = 10, class = 'Armor', recordType = 0 },
    },
  }

  local function withEnv(spec, fn)
    local env = mocks.install(spec)
    local ok, err = pcall(fn, env)
    mocks.uninstall()
    if not ok then error(err, 0) end
  end

  it('takes one slot off and leaves the rest of the outfit on', function()
    withEnv(SPEC, function(env)
      local ex = executorMod.new(env, cfg, {})
      assert.is_true(ex:equip('cuirass'))
      assert.is_true(ex:equip('helm'))
      local slots = env.types.Actor.EQUIPMENT_SLOT
      local ok = ex:unequip('Cuirass')
      assert.is_true(ok)
      local worn = env._equipmentBySlot()
      assert.is_nil(worn[slots.Cuirass])
      assert.equals('helm', worn[slots.Helmet])
    end)
  end)

  it('says so when the slot is empty, and does not call the engine', function()
    withEnv(SPEC, function(env)
      local ex = executorMod.new(env, cfg, {})
      local calls = #env._equipCalls
      local ok, why = ex:unequip('Cuirass')
      assert.is_false(ok)
      assert.is_true(why:find('nothing is worn') ~= nil)
      assert.equals(calls, #env._equipCalls)
    end)
  end)

  it('refuses a slot name the engine does not have', function()
    withEnv(SPEC, function(env)
      local ok, why = executorMod.new(env, cfg, {}):unequip('Tail')
      assert.is_false(ok)
      assert.is_true(why:find('unknown equipment slot') ~= nil)
    end)
  end)
end)
