-- tests/spec/townSeek_spec.lua
-- Head for the nearest town when out in the wild -- scripts/idle/townSeek.lua.
describe('idle.townSeek', function()
  local townSeek = require('scripts.idle.townSeek')
  local goalScoring = require('scripts.idle.goalScoring')
  local config = require('scripts.idle.config')

  local function player(x, y, cell)
    return { position = { x = x, y = y, z = 0 }, cell = cell or { name = 'Bitter Coast Region', isExterior = true } }
  end

  it('finds the closest town', function()
    local town = townSeek.nearest({ x = -12000, y = -60000, z = 0 })
    assert.equals('Seyda Neen', town.name)
    local balmora = townSeek.nearest({ x = -20000, y = -14000, z = 0 })
    assert.equals('Balmora', balmora.name)
  end)

  it('refuses a missing or malformed position', function()
    assert.is_nil(townSeek.nearest(nil))
    assert.is_nil(townSeek.nearest({ x = 'a' }))
  end)

  it('hops no further than HOP, and lands exactly when close', function()
    local far = townSeek.hop({ x = 0, y = 0, z = 5 }, { x = 30000, y = 0 })
    assert.is_true(math.abs(far.x - townSeek.HOP) < 1e-6)
    assert.equals(5, far.z)
    local near = townSeek.hop({ x = 0, y = 0, z = 0 }, { x = 100, y = 0 })
    assert.equals(100, near.x)
  end)

  it('wants to go to town from the wilderness only', function()
    local cfg = config.new()
    assert.is_true(townSeek.assess(player(-30000, -50000), cfg).wilderness)
    assert.is_false(townSeek.assess(player(0, 0, { name = 'Balmora', isExterior = true }), cfg).wilderness)
    assert.is_false(townSeek.assess(player(0, 0, { name = 'Balmora, Hlaalu Council Manor', isExterior = false }), cfg).wilderness)
  end)

  it('stops once it is at the town middle', function()
    local cfg = config.new()
    local t = townSeek.assess(player(-12288 + 100, -69632, { name = 'Ascadian Isles Region', isExterior = true }), cfg)
    assert.is_true(t.wilderness)
    assert.is_nil(t.dest)
  end)

  it('can be switched off, and extended', function()
    local cfg = config.new()
    cfg.behaviour.seekTown = false
    assert.is_false(townSeek.assess(player(-30000, -50000), cfg).wilderness)
    cfg.behaviour.seekTown = true
    cfg.behaviour.extraTowns = { { name = 'Nowhere', gridX = 50, gridY = 50 } }
    assert.equals('Nowhere', townSeek.nearest({ x = 50 * 8192, y = 50 * 8192 }, cfg).name)
  end)

  it('scores as a goal with a move command, and not at all in town', function()
    townSeek.install(goalScoring)
    townSeek.install(goalScoring) -- idempotent
    local count = 0
    for _, id in ipairs(goalScoring.ids()) do if id == 'seek_town' then count = count + 1 end end
    assert.equals(1, count)
    local cfg = config.new()
    local world = { town = townSeek.assess(player(-30000, -50000), cfg) }
    local row
    for _, r in ipairs(goalScoring.rank(require('scripts.idle.statCrunch').compute({}, nil), nil, world, cfg)) do if r.id == 'seek_town' then row = r end end
    assert.is_true(row.score > 0)
    local cmds = townSeek.commands(world)
    assert.equals('move', cmds[1].type)
    assert.equals(0, #townSeek.commands({ town = { wilderness = false } }))
  end)
end)
