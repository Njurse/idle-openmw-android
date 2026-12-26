describe('runtime.chargenApply', function()
  local apply = require('scripts.runtime.chargenApply')
  local chargen = require('scripts.idle.chargen')

  -- A fake of the fork's API: setCharacter records what it was given and updates the "record".
  local function fakeEnv(opts)
    opts = opts or {}
    local rec = { name = 'player', race = 'imperial', class = 'warrior', isMale = true }
    local sign = 'wombburned'
    local env = { calls = {}, player = {} }
    local Player = {
      isCharGenFinished = function() return opts.finished == true end,
      getBirthSign = function() return sign end,
      finishCharGen = function() env.calls[#env.calls + 1] = 'finish' end,
    }
    if not opts.stock then
      Player.setCharacter = function(_, s)
        env.calls[#env.calls + 1] = s
        if opts.throws then error('Failed to find race') end
        if s.name then rec.name = s.name end
        if s.race then rec.race = s.race:lower(); rec.isMale = not s.female end
        if s.class then rec.class = s.class end
        if s.birthSign then sign = s.birthSign:lower() end
      end
    end
    env.types = {
      Player = Player,
      NPC = {
        record = function() return rec end,
        classes = { createRecordDraft = function(t) return t end },
      },
    }
    env.world = { createRecord = function(draft) draft.id = 'custom_' .. draft.name; return draft end }
    return env
  end

  local function sheet()
    return { name = 'Dralas', race = 'Dark Elf', female = false, class = 'Thief', birthSign = 'Fay' }
  end

  it('passes a valid sheet to setCharacter and verifies the read-back', function()
    local env = fakeEnv()
    local result = apply.apply(env, sheet())
    assert.is_true(result.ok)
    assert.equals(0, #result.mismatches)
    assert.equals('Dralas', env.calls[1].name)
    assert.equals('Dark Elf', env.calls[1].race)
    assert.equals('dralas', result.applied.name:lower())
  end)

  it('refuses an invalid sheet before touching the engine', function()
    local env = fakeEnv()
    local bad = sheet()
    bad.race = 'Hobbit'
    local result = apply.apply(env, bad)
    assert.is_false(result.ok)
    assert.equals(0, #env.calls)
  end)

  it('says plainly when the engine lacks the fork binding', function()
    local result = apply.apply(fakeEnv({ stock = true }), sheet())
    assert.is_false(result.ok)
    assert.is_true(result.errors[1]:find('fork', 1, true) ~= nil)
  end)

  it('reports an engine error instead of throwing', function()
    local result = apply.apply(fakeEnv({ throws = true }), sheet())
    assert.is_false(result.ok)
    assert.is_true(result.errors[1]:find('setCharacter failed', 1, true) ~= nil)
  end)

  it('creates a class record for a custom class and selects it by id', function()
    local env = fakeEnv()
    local s = sheet()
    s.class = { custom = true, name = 'Windrunner', specialization = 'stealth',
      attributes = { 'speed', 'agility' },
      major = { 'sneak', 'acrobatics', 'athletics', 'marksman', 'lightarmor' },
      minor = { 'shortblade', 'security', 'mercantile', 'speechcraft', 'alchemy' } }
    local result = apply.apply(env, s)
    assert.is_true(result.ok)
    assert.equals('custom_Windrunner', env.calls[1].class)
  end)

  it('finishes character generation only when asked, and only once', function()
    local env = fakeEnv()
    apply.apply(env, sheet())
    assert.equals(1, #env.calls)
    local env2 = fakeEnv()
    local result = apply.apply(env2, sheet(), { finish = true })
    assert.is_true(result.finished)
    assert.equals('finish', env2.calls[2])
    local env3 = fakeEnv({ finished = true })
    assert.is_false(apply.apply(env3, sheet(), { finish = true }).finished)
  end)

  it('flags a read-back that disagrees with the request', function()
    local env = fakeEnv()
    env.types.Player.setCharacter = function() end -- engine silently ignores it
    local result = apply.apply(env, sheet())
    assert.is_true(result.ok)
    assert.is_true(#result.mismatches > 0)
  end)

  it('applies every random sheet the generator can make', function()
    for seed = 1, 100 do
      local env = fakeEnv()
      local result = apply.apply(env, chargen.random(seed, nil, { customChance = 0.3 }))
      assert.is_true(result.ok, 'seed ' .. seed)
    end
  end)
end)
