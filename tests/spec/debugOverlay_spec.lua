describe('runtime.debugOverlay', function()
  local mocks = require('tests.mocks.openmw')
  local panels = require('tests.fixtures.panel')
  local SCREEN = { x = 1080, y = 2340 }

  local function load(idle)
    local env = mocks.install({ screen = SCREEN })
    env.interfaces.IdleOpenMW = idle
    package.loaded['scripts/debugOverlay'] = nil
    local ok, script = pcall(require, 'scripts/debugOverlay')
    if not ok then mocks.uninstall(); error(script, 0) end
    return env, script
  end

  local function stub(panel)
    local calls = {}
    return {
      calls = calls,
      panel = function() return panel end,
      getConfig = function() return panel.config end,
      narration = function() return 'Heading to Balmora' end,
      act = function(action, payload) calls[#calls + 1] = { action = action, payload = payload }; return true end,
    }
  end

  local function live(env)
    local out = {}
    for _, e in ipairs(env._createdElements) do if not e.destroyed then out[#out + 1] = e end end
    return out
  end

  local function tapLayer(env)
    for _, e in ipairs(live(env)) do
      if e.layout.events and e.layout.events.mouseRelease then return e end
    end
  end

  it('loads and ticks without throwing', function()
    local env, script = load(stub(panels.panel()))
    local ok, err = pcall(function() for _ = 1, 10 do script.engineHandlers.onUpdate(0.3) end end)
    mocks.uninstall()
    assert.is_true(ok, tostring(err))
  end)

  it('draws the goal and the narration', function()
    local env, script = load(stub(panels.panel()))
    pcall(script.engineHandlers.onUpdate, 0.6)
    local texts = {}
    for _, e in ipairs(live(env)) do texts[#texts + 1] = e.layout.props.text end
    mocks.uninstall()
    local joined = table.concat(texts, '|')
    assert.is_not_nil(joined:find('fight', 1, true))
    assert.is_not_nil(joined:find('Heading to Balmora', 1, true))
  end)

  it('a world tap on the tap layer calls act(walk_to)', function()
    local idle = stub(panels.panel())
    local env, script = load(idle)
    pcall(script.engineHandlers.onUpdate, 0.6)
    local layer = tapLayer(env)
    assert.is_not_nil(layer)
    layer.layout.events.mouseRelease({ position = { x = 700, y = 1500 } })
    mocks.uninstall()
    assert.equals('walk_to', idle.calls[1].action)
    assert.equals(700, idle.calls[1].payload.x)
    assert.equals(1500, idle.calls[1].payload.y)
  end)

  it('ignores a tap that lands on the card', function()
    local idle = stub(panels.panel())
    local env, script = load(idle)
    pcall(script.engineHandlers.onUpdate, 0.6)
    local layer = tapLayer(env)
    local card = require('scripts.idle.debugLayout').compute(SCREEN, nil).card
    layer.layout.events.mouseRelease({ position = { x = card.x + 10, y = card.y + 10 } })
    mocks.uninstall()
    assert.equals(0, #idle.calls)
  end)
end)
