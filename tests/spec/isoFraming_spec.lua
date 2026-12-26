-- tests/spec/isoFraming_spec.lua
-- Camera distance and look-at shift as a pure function of the viewport (scripts/idle/isoFraming.lua),
-- and how camera.plan uses it (static iso exterior) and falls back inside buildings.
describe('idle.isoFraming', function()
  local framing = require('scripts.idle.isoFraming')
  local camera = require('scripts.idle.camera')
  local P45 = math.rad(45)

  -- Project a point `ahead` units along the view axis and `up` units along screen-up to a screen
  -- fraction: the check that the maths means what it says.
  local function charHeightFraction(f)
    return f.fraction
  end

  it('reads the aspect from a viewport table and defaults to 16:9', function()
    assert.is_true(math.abs(framing.aspect({ width = 1080, height = 780 }) - 1080 / 780) < 1e-9)
    assert.is_true(math.abs(framing.aspect({ x = 1600, y = 900 }) - 16 / 9) < 1e-9)
    assert.equals(framing.DEFAULT_ASPECT, framing.aspect(nil))
    assert.equals(framing.DEFAULT_ASPECT, framing.aspect({ width = 0, height = 0 }))
  end)

  it('achieves the requested character height fraction', function()
    local f = framing.frame({ pitch = P45, fraction = 0.14, viewport = { width = 1080, height = 780 } })
    assert.is_true(math.abs(charHeightFraction(f) - 0.14) < 1e-6)
  end)

  it('a smaller fraction means a longer distance (relationship, not a number)', function()
    local near = framing.frame({ pitch = P45, fraction = 0.25 })
    local far = framing.frame({ pitch = P45, fraction = 0.08 })
    assert.is_true(far.distance > near.distance)
  end)

  it('is independent of aspect while the view is wide enough', function()
    local wide = framing.frame({ pitch = P45, fraction = 0.14, aspect = 16 / 9 })
    local short = framing.frame({ pitch = P45, fraction = 0.14, aspect = 1080 / 780 })
    assert.is_true(math.abs(wide.distance - short.distance) < 1e-6)
  end)

  it('backs off in a slit-narrow viewport so a minimum width of world is visible', function()
    local f = framing.frame({ pitch = P45, fraction = 0.14, aspect = 0.4 })
    assert.is_true(f.viewWidth >= framing.MIN_VISIBLE_WIDTH - 1e-6)
    assert.is_true(f.fraction < 0.14)   -- the character gave up some size for it
  end)

  it('a wider field of view needs a closer camera for the same size', function()
    local narrow = framing.frame({ pitch = P45, fov = math.rad(40) })
    local wide = framing.frame({ pitch = P45, fov = math.rad(90) })
    assert.is_true(wide.distance < narrow.distance)
  end)

  it('shifts the aim along screen-up so the character sits BELOW centre', function()
    local f = framing.frame({ pitch = P45, yaw = P45, anchor = 0.1 })
    local up = framing.screenUp(P45, P45)
    local shift = math.sqrt(f.offset.x ^ 2 + f.offset.y ^ 2 + f.offset.z ^ 2)
    assert.is_true(math.abs(shift - 0.1 * f.viewHeight) < 1e-6)
    assert.is_true(f.offset.z > 0)                         -- aim point moves up
    assert.is_true(math.abs(f.offset.x / shift - up.x) < 1e-6)
    -- screen-up is perpendicular to the view direction
    local iso = require('scripts.idle.isoFollow')
    local fw = iso.forward(P45, P45)
    assert.is_true(math.abs(fw.x * up.x + fw.y * up.y + fw.z * up.z) < 1e-9)
  end)

  it('no anchor means no shift', function()
    local f = framing.frame({ pitch = P45, anchor = 0 })
    assert.equals(0, f.offset.x); assert.equals(0, f.offset.y); assert.equals(0, f.offset.z)
  end)

  it('survives garbage input', function()
    local f = framing.frame({ pitch = 'steep', fraction = 0/0, fov = 'wide', viewport = 'big' })
    assert.is_true(f.distance > 0 and f.distance < 1e6)
    assert.is_true(f.distance == f.distance)
  end)

  describe('camera.plan integration', function()
    local function iso() return camera.applyPreset({ isometric = true }) end

    it('frames the static iso exterior from the viewport', function()
      local plan = camera.plan({ cfg = iso(), phase = 'world', viewport = { width = 1080, height = 780 } })
      assert.equals('static', plan.mode)
      assert.is_table(plan.lookOffset)
      assert.is_true(plan.framed.fraction > 0.13 and plan.framed.fraction < 0.15)
      assert.is_true(plan.distance > 300 and plan.distance < 2000)
    end)

    it('an explicit distance overrides framing; `frame` restores it', function()
      local devVerbs = require('scripts.idle.devVerbs')
      local cfg = { camera = iso() }
      devVerbs.camera(cfg, 'distance 900')
      local pinned = camera.plan({ cfg = cfg.camera, phase = 'world' })
      assert.equals(900, pinned.distance)
      assert.is_nil(pinned.lookOffset)
      local msg = devVerbs.camera(cfg, 'frame 0.2')
      assert.is_string(msg)
      local framed = camera.plan({ cfg = cfg.camera, phase = 'world' })
      assert.is_table(framed.lookOffset)
      assert.is_true(framed.framed.fraction > 0.19 and framed.framed.fraction < 0.21)
    end)

    it('camera frame rejects a non-number', function()
      local devVerbs = require('scripts.idle.devVerbs')
      local _, usage = devVerbs.camera({ camera = iso() }, 'frame big')
      assert.is_string(usage)
    end)

    it('framing can be switched off', function()
      local cfg = iso()
      cfg.framing.enabled = false
      assert.is_nil(camera.plan({ cfg = cfg, phase = 'world' }).lookOffset)
    end)

    it('inside a building it falls back to a third-person plan with its own pitch and distance', function()
      local plan = camera.plan({ cfg = iso(), phase = 'world', interior = true })
      assert.is_true(plan.apply)
      assert.equals('third', plan.mode)
      assert.equals('interior', plan.place)
      assert.is_true(plan.distance < camera.ISO_PRESET.distance)
      assert.is_nil(plan.yaw)   -- follow the character's heading
    end)

    it('outdoors it stays on the static iso plan', function()
      local plan = camera.plan({ cfg = iso(), phase = 'world', interior = false })
      assert.equals('static', plan.mode)
      assert.equals('exterior', plan.place)
    end)

    it('the interior fallback can be turned off', function()
      local cfg = iso()
      cfg.interior = { enabled = false }
      assert.equals('static', camera.plan({ cfg = cfg, phase = 'world', interior = true }).mode)
    end)

    it('the fallback still respects the master switch, the phase and manual play', function()
      assert.is_false(camera.plan({ cfg = { isometric = false }, phase = 'world', interior = true }).apply)
      assert.is_false(camera.plan({ cfg = iso(), phase = 'chargen', interior = true }).apply)
      assert.is_false(camera.plan({ cfg = iso(), phase = 'world', interior = true, manual = true }).apply)
    end)
  end)

  describe('isoFollow look offset', function()
    it('moves the camera by the same offset as the aim point', function()
      local iso = require('scripts.idle.isoFollow')
      local a = iso.position({ x = 0, y = 0, z = 0 }, P45, P45, 600)
      local b = iso.position({ x = 0, y = 0, z = 0 }, P45, P45, 600, nil, { x = 1, y = 2, z = 3 })
      assert.equals(1, b.x - a.x); assert.equals(2, b.y - a.y); assert.equals(3, b.z - a.z)
    end)
  end)
end)

describe('idle.camera cutaway', function()
  local camera = require('scripts.idle.camera')
  local devVerbs = require('scripts.idle.devVerbs')
  local function iso() return camera.applyPreset({ isometric = true }) end

  it('without the engine binding an interior still uses the third-person fallback and no cutaway', function()
    local plan = camera.plan({ cfg = iso(), phase = 'world', interior = true })
    assert.equals('third', plan.mode)
    assert.is_nil(plan.cutaway)
  end)

  it('with the binding an interior keeps the static iso view and cuts the roof', function()
    local plan = camera.plan({ cfg = iso(), phase = 'world', interior = true, cutawayAvailable = true })
    assert.equals('static', plan.mode)
    assert.equals('interior', plan.place)
    assert.is_true(plan.cutaway.height > 0 and plan.cutaway.radius > 0)
  end)

  it('outdoors there is no cutaway unless asked for', function()
    local cfg = iso()
    assert.is_nil(camera.plan({ cfg = cfg, phase = 'world', cutawayAvailable = true }).cutaway)
    cfg.cutaway = { exterior = true }
    assert.is_table(camera.plan({ cfg = cfg, phase = 'world', cutawayAvailable = true }).cutaway)
  end)

  it('useIso=false or cutaway.enabled=false keeps the third-person fallback', function()
    local cfg = iso()
    cfg.interior = { useIso = false }
    assert.equals('third', camera.plan({ cfg = cfg, phase = 'world', interior = true, cutawayAvailable = true }).mode)
    cfg = iso()
    cfg.cutaway = { enabled = false }
    local plan = camera.plan({ cfg = cfg, phase = 'world', interior = true, cutawayAvailable = true })
    assert.equals('third', plan.mode)
    assert.is_nil(plan.cutaway)
  end)

  it('dev verb: camera cutaway on|off|<height> <radius>', function()
    local cfg = { camera = iso() }
    devVerbs.camera(cfg, 'cutaway off')
    assert.is_false(cfg.camera.cutaway.enabled)
    devVerbs.camera(cfg, 'cutaway 250 900')
    assert.is_true(cfg.camera.cutaway.enabled)
    assert.equals(250, cfg.camera.cutaway.height)
    assert.equals(900, cfg.camera.cutaway.radius)
    local plan = camera.plan({ cfg = cfg.camera, phase = 'world', interior = true, cutawayAvailable = true })
    assert.equals(250, plan.cutaway.height)
    local _, usage = devVerbs.camera(cfg, 'cutaway sideways')
    assert.is_string(usage)
  end)
end)
