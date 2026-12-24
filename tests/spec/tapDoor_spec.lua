-- tests/spec/tapDoor_spec.lua
-- Tapping a house walks to its door: scripts/idle/tapDoor.lua.
describe('idle.tapDoor', function()
  local tapDoor = require('scripts.idle.tapDoor')

  local player = { position = { x = 0, y = 0, z = 0 } }
  local function wall(x, y) return { hit = true, kind = 'world', structure = true,
    position = { x = x, y = y, z = 100 } } end
  local function door(id, x, y, extra)
    local d = { id = id, name = id, position = { x = x, y = y, z = 0 }, object = { id = id }, isTeleport = true }
    for k, v in pairs(extra or {}) do d[k] = v end
    return d
  end

  it('picks the door nearest the tapped wall', function()
    local doors = { door('far', 1200, 0), door('near', 400, 100) }
    local chosen = tapDoor.choose({ x = 500, y = 0, z = 100 }, player.position, doors)
    assert.equals('near', chosen.id)
  end)

  it('ignores doors beyond the radius', function()
    assert.is_nil(tapDoor.choose({ x = 0, y = 0, z = 0 }, nil, { door('x', 5000, 0) }))
  end)

  it('prefers a door on the player side over one slightly nearer on the far side', function()
    -- player at origin, tap at x=1000; one door at x=800 (near side, 200 away), one at x=1150 (far side, 150 away)
    local chosen = tapDoor.choose({ x = 1000, y = 0, z = 0 }, player.position,
      { door('behind', 1150, 0), door('front', 800, 0) })
    assert.equals('front', chosen.id)
  end)

  it('a tap on a wall becomes an enter-the-door intent with an activate target', function()
    local intent = tapDoor.intent(wall(500, 0), player, { door('d', 450, 0) })
    assert.equals('enter', intent.kind)
    assert.is_true(intent.viaBuilding)
    assert.equals('d', intent.target.id)
    assert.is_true(intent.dest.x < 450, 'stops short of the door')
  end)

  it('stops at a locked door without activating it', function()
    local intent = tapDoor.intent(wall(500, 0), player, { door('d', 450, 0, { locked = true }) })
    assert.equals('walk', intent.kind)
    assert.is_true(intent.locked)
    assert.is_nil(intent.target)
  end)

  it('declines when it is not a building tap or no door is near', function()
    assert.is_nil(tapDoor.intent({ hit = true, kind = 'world', position = { x = 1, y = 1, z = 1 } }, player,
      { door('d', 10, 10) }))
    assert.is_nil(tapDoor.intent(wall(500, 0), player, {}))
  end)

  it('survives doors with unreadable positions', function()
    local chosen = tapDoor.choose({ x = 0, y = 0, z = 0 }, nil, { { position = 'nope' }, door('ok', 10, 0) })
    assert.equals('ok', chosen.id)
  end)
end)
