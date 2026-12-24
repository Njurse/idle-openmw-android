-- tests/spec/dialogueGuard_spec.lua
-- A talk goal's Dialogue window must not pause the world forever: scripts/idle/dialogueGuard.lua.
describe('idle.dialogueGuard', function()
  local dialogueGuard = require('scripts.idle.dialogueGuard')

  local function run(frames, modes, opts)
    local guard, closed = dialogueGuard.new(), nil
    for i = 1, frames do
      if dialogueGuard.step(guard, modes, opts) == 'close' then closed = closed or i end
    end
    return closed, guard
  end

  it('closes a Dialogue window that stays open', function()
    assert.equals(10, (run(50, { 'Dialogue' }, { frames = 10 })))
  end)

  it('has a default long enough to read a line but not to wedge the run', function()
    local closed = run(2000, { 'Dialogue' })
    assert.is_true(closed ~= nil and closed >= 120 and closed <= 1200, tostring(closed))
  end)

  it('ignores other windows and an empty stack', function()
    assert.is_nil((run(2000, { 'Barter' }, { frames = 10 })))
    assert.is_nil((run(2000, {}, { frames = 10 })))
    assert.is_nil((run(2000, nil, { frames = 10 })))
  end)

  it('restarts the count when the window closes by itself', function()
    local guard = dialogueGuard.new()
    for _ = 1, 9 do dialogueGuard.step(guard, { 'Dialogue' }, { frames = 10 }) end
    dialogueGuard.step(guard, {}, { frames = 10 })
    assert.is_nil(dialogueGuard.step(guard, { 'Dialogue' }, { frames = 10 }))
  end)

  it('leaves the player alone when they have the controls', function()
    assert.is_nil((run(2000, { 'Dialogue' }, { frames = 10, auto = false })))
  end)
end)
