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
  describe('where to stand', function()
    -- a navmesh where the area x < 0 is a wall: nothing snaps there, everything else is ground
    local function nav(blocked)
      return {
        snap = function(p)
          if blocked(p) then return nil end
          return { x = p.x, y = p.y, z = p.z }
        end,
        findPath = function(from, to)
          if blocked(to) then return false, nil end
          return true, { { x = to.x, y = to.y, z = to.z } }
        end,
      }
    end

    it('generates candidates all within reach of the door, front first', function()
      local points = tapDoor.approachPoints({ x = 0, y = 0, z = 0 }, 0)
      assert.is_true(#points >= 8)
      assert.is_true(points[1].y > 0, 'yaw 0 faces +y, the front is first')
      for _, p in ipairs(points) do
        assert.is_true(math.sqrt(p.x * p.x + p.y * p.y) <= tapDoor.REACH)
      end
    end)

    it('skips standing points inside the wall and takes a reachable one', function()
      -- the door is at the origin; the player is behind it at y = -300, and y < 0 is the building
      local result = tapDoor.resolveApproach({ position = { x = 0, y = 0, z = 0 }, yaw = 0 },
        { x = 0, y = 300, z = 0 }, nav(function(p) return p.y < -20 end))
      assert.is_not_nil(result.point)
      assert.is_true(result.point.y > -20, 'not in the wall')
      assert.is_true(result.reachable >= 1)
    end)

    it('takes the shortest walk among the reachable points', function()
      local result = tapDoor.resolveApproach({ position = { x = 0, y = 0, z = 0 }, yaw = 0 },
        { x = 900, y = 0, z = 0 }, nav(function() return false end))
      assert.is_true(result.point.x > 0, 'the side of the door facing the player')
    end)

    it('reports no reachable approach rather than a wall point', function()
      local result = tapDoor.resolveApproach({ position = { x = 0, y = 0, z = 0 }, yaw = 0 },
        { x = 500, y = 0, z = 0 }, nav(function() return true end))
      assert.is_nil(result.point)
      assert.equals('no reachable approach', result.reason)
    end)

    it('rejects a point the navmesh had to drag out of a wall', function()
      local dragged = {
        snap = function(p) return { x = p.x + 500, y = p.y, z = p.z } end,
        findPath = function() return true, {} end,
      }
      local result = tapDoor.resolveApproach({ position = { x = 0, y = 0, z = 0 } },
        { x = 500, y = 0, z = 0 }, dragged)
      assert.is_nil(result.point)
    end)

    it('aim() rewrites the intent destination', function()
      local intent = { kind = 'enter', dest = { x = -50, y = -50, z = 0 } }
      local ok = tapDoor.aim(intent, { position = { x = 0, y = 0, z = 0 }, yaw = 0 },
        { x = 0, y = 400, z = 0 }, nav(function(p) return p.y < -20 end))
      assert.is_true(ok)
      assert.is_true(intent.dest.y > -20)
      assert.is_not_nil(intent.approachTag)
    end)
  end)
end)
