-- tests/spec/isoFollow_spec.lua
describe('idle.isoFollow', function()
  local iso = require('scripts.idle.isoFollow')
  local RAD = math.pi / 180
  local origin = { x = 0, y = 0, z = 0 }

  local function near(a, b) return math.abs(a - b) < 1e-6 end

  it('looks down for positive pitch and sits above the target', function()
    assert.is_true(iso.forward(0, 45 * RAD).z < 0)
    local pos = iso.position(origin, 45 * RAD, 45 * RAD, 650, 0)
    assert.is_true(pos.z > 0)
  end)

  it('is exactly `distance` from the look-at point, along the reverse view direction', function()
    local pos = iso.position(origin, 45 * RAD, 45 * RAD, 650, 0)
    local length = math.sqrt(pos.x ^ 2 + pos.y ^ 2 + pos.z ^ 2)
    assert.is_true(near(length, 650))
    local f = iso.forward(45 * RAD, 45 * RAD)
    assert.is_true(near(pos.x, -f.x * 650) and near(pos.y, -f.y * 650) and near(pos.z, -f.z * 650))
  end)

  it('yaw 0 faces north, so the camera sits south of the target', function()
    local pos = iso.position(origin, 0, 30 * RAD, 100, 0)
    assert.is_true(pos.y < 0)
    assert.is_true(near(pos.x, 0))
  end)

  it('aims at the chest: the height offset raises the look-at point', function()
    local flat = iso.position(origin, 0, 0, 100, 0)
    local lifted = iso.position(origin, 0, 0, 100, 60)
    assert.is_true(near(lifted.z - flat.z, 60))
  end)

  it('smoothing closes part of the gap, and snaps when off', function()
    local from, to = { x = 0, y = 0, z = 0 }, { x = 100, y = 0, z = 0 }
    local halfway = iso.smooth(from, to, 1 / 60, 0.5)
    assert.is_true(near(halfway.x, 50))
    assert.equals(100, iso.smooth(from, to, 1 / 60, 0).x)
    assert.equals(100, iso.smooth(nil, to, 1 / 60, 0.5).x)
    local slow = iso.smooth(from, to, 1 / 30, 0.5)   -- two frames' worth
    assert.is_true(near(slow.x, 75))
  end)

  it('snaps on a teleport-sized jump instead of gliding', function()
    local params = { yaw = 0, pitch = 0.8, distance = 500, height = 0, smoothing = 0.1 }
    local first = iso.step(nil, origin, params, 1 / 60)
    local far = iso.step(first, { x = 50000, y = 0, z = 0 }, params, 1 / 60)
    assert.is_true(near(far.x, 50000))
    local near_step = iso.step(first, { x = 100, y = 0, z = 0 }, params, 1 / 60)
    assert.is_true(near_step.x < 100 and near_step.x > 0)
  end)
end)
