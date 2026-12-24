-- tests/spec/heartbeat_spec.lua
describe('idle.heartbeat', function()
  local heartbeat = require('scripts.idle.heartbeat')

  it('prints goal, health fraction and position on one line', function()
    local line = heartbeat.line(
      { goal = 'explore', healthFraction = 0.853, acting = true,
        topGoals = { { id = 'explore', score = 0.5 }, { id = 'idle', score = 0.1 } } },
      { position = { x = 4060.4, y = 4096, z = 846 } })
    assert.is_true(line:find('goal=explore', 1, true) ~= nil)
    assert.is_true(line:find('hp=0.85', 1, true) ~= nil)
    assert.is_true(line:find('pos=(4060,4096,846)', 1, true) ~= nil)
    assert.is_true(line:find('explore:0.50,idle:0.10', 1, true) ~= nil)
    assert.is_nil(line:find('\n', 1, true))
  end)

  it('survives having nothing yet', function()
    local line = heartbeat.line(nil, nil)
    assert.is_true(line:find('goal=?', 1, true) ~= nil)
    assert.is_true(line:find('pos=?', 1, true) ~= nil)
  end)
end)
