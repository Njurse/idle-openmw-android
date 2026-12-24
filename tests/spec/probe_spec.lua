describe('runtime.probe', function()
  local mocks = require('tests.mocks.openmw')
  local probe = require('scripts.runtime.probe')
  local uiReport = require('scripts.idle.uiReport')

  local SPEC = {
    level = 4,
    skills = { athletics = 30 },
    attributes = { luck = 50 },
    inventory = {
      { id = 'steel', count = 1, class = 'Weapon', recordType = 1, damage = 22 },
      { id = 'cuirass', count = 1, class = 'Armor', recordType = 1, armor = 30 },
    },
  }
  local function withEnv(fn)
    local env = mocks.install(SPEC)
    local ok, err = pcall(fn, env)
    mocks.uninstall()
    if not ok then error(err, 0) end
  end

  it('parses as a dev verb', function()
    assert.equals(uiReport.parseCommand('probe growth').verb, 'probe')
  end)

  it('checks growth writes and leaves the character unchanged', function()
    withEnv(function(env)
      local lines = probe.run(env, 'growth')
      assert.equals(#lines, 6)       -- three checks, each with both call forms
      for _, l in ipairs(lines) do assert.is_true(l:find('PASS', 1, true) ~= nil) end
      assert.equals(env.types.NPC.stats.skills.athletics(env.self.object).base, 30)
      assert.equals(env.types.NPC.stats.attributes.luck(env.self.object).base, 50)
      assert.equals(env.types.Actor.stats.level(env.self.object).current, 4)
    end)
  end)

  it('reports a refused write as a FAIL with the engine words', function()
    withEnv(function(env)
      local real = env.types.NPC.stats.skills.athletics
      env.types.NPC.stats.skills.athletics = function()
        return setmetatable({}, { __index = { base = 30 }, __newindex = function() error('read only (test)') end })
      end
      local lines = probe.run(env, 'growth')
      assert.is_true(lines[1]:find('growth.skill(self) FAIL', 1, true) ~= nil)
      assert.is_true(lines[1]:find('read only (test)', 1, true) ~= nil)
      env.types.NPC.stats.skills.athletics = real
    end)
  end)

  it('says so when no weapon or armor is carried', function()
    local env = mocks.install({})
    local lines = probe.run(env, 'records')
    mocks.uninstall()
    assert.is_true(lines[1]:find('records FAIL', 1, true) ~= nil)
  end)

  it('round-trips the outfit', function()
    withEnv(function(env)
      local lines = probe.run(env, 'outfit')
      local text = table.concat(lines, '\n')
      assert.is_true(text:find('outfit.write(self) PASS', 1, true) ~= nil)
      assert.is_true(text:find('outfit.write(self.object) PASS', 1, true) ~= nil)
    end)
  end)

  it('lists weapon and armor figures', function()
    withEnv(function(env)
      local text = table.concat(probe.run(env, 'records'), '\n')
      assert.is_true(text:find('steel type=', 1, true) ~= nil)
      assert.is_true(text:find('records.weapon PASS', 1, true) ~= nil)
      assert.is_true(text:find('cuirass type=Cuirass slot=Cuirass armor=30', 1, true) ~= nil)
    end)
  end)

  it('shows usage for an unknown probe', function()
    assert.is_true(probe.run({}, 'nope')[1]:find('growth', 1, true) ~= nil)
  end)
end)
