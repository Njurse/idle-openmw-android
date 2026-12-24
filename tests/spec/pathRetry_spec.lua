-- tests/spec/pathRetry_spec.lua
-- What to do when a walk fails: scripts/idle/pathRetry.lua (pure), and how the executor
-- (scripts/runtime/moveRecovery.lua) and the director use it.
describe('idle.pathRetry', function()
  local pathRetry = require('scripts.idle.pathRetry')
  local rngMod = require('scripts.idle.rng')
  local here = { x = 100, y = 200, z = 5 }
  local dest = { x = 5000, y = 6000, z = 0 }

  local function fresh(opts)
    opts = opts or {}
    opts.rng = opts.rng or rngMod.new(7)
    local retry = pathRetry.new(opts)
    retry:begin(dest)
    return retry
  end

  it('changes the approach in a fixed order, then gives up', function()
    local retry = fresh()
    local kinds = {}
    for i = 1, 8 do
      local action = retry:failed(here, 'failed')
      kinds[#kinds + 1] = action.kind
      if action.kind == 'giveup' then break end
    end
    assert.equals('snap,straight,sidestep,sidestep,giveup', table.concat(kinds, ','))
  end)

  it('skips the snap stage when the nav port cannot snap', function()
    local retry = fresh()
    assert.equals('straight', retry:failed(here, 'failed', { canSnap = false }).kind)
  end)

  it('re-aims, then straight-lines, at the ORIGINAL destination', function()
    local retry = fresh()
    local snap = retry:failed(here, 'failed')
    local straight = retry:failed(here, 'failed')
    assert.equals(dest.x, snap.dest.x)
    assert.equals(dest.x, straight.dest.x)
    assert.is_true(straight.seconds > 0)
  end)

  it('sidesteps 300-800 units away, in any direction, deterministically', function()
    local seen = {}
    local retry = fresh()
    for _ = 1, 60 do
      retry:begin(dest)
      retry:failed(here, 'failed'); retry:failed(here, 'failed')
      local step = retry:failed(here, 'failed')
      assert.equals('sidestep', step.kind)
      local dx, dy = step.dest.x - here.x, step.dest.y - here.y
      local length = math.sqrt(dx * dx + dy * dy)
      assert.is_true(length >= 300 - 1e-6 and length <= 800 + 1e-6, 'sidestep length ' .. length)
      seen[#seen + 1] = math.atan2 and math.atan2(dx, dy) or math.atan(dx, dy)
    end
    table.sort(seen)
    assert.is_true(seen[#seen] - seen[1] > math.pi, 'the sidestep should point every which way')

    local a, b = fresh({ rng = rngMod.new(3) }), fresh({ rng = rngMod.new(3) })
    for _ = 1, 2 do a:failed(here, 'x'); b:failed(here, 'x') end
    assert.equals(a:failed(here, 'x').dest.x, b:failed(here, 'x').dest.x)
  end)

  it('treats one failed frame as noise but failLimit in a row as a verdict', function()
    local retry = fresh({ failLimit = 3 })
    assert.is_false(retry:observe('failed'))
    assert.is_false(retry:observe('failed'))
    assert.is_true(retry:observe('failed'))
    -- progress resets the count
    local again = fresh({ failLimit = 3 })
    again:observe('failed'); again:observe('failed'); again:observe('moving')
    assert.is_false(again:observe('failed'))
  end)

  it('treats stuck and short as verdicts at once', function()
    local retry = fresh()
    assert.is_true(retry:observe('stuck'))
    assert.is_true(retry:observe('short'))
  end)

  it('begin() forgets the last walk', function()
    local retry = fresh()
    for _ = 1, 5 do retry:failed(here, 'x') end
    retry:begin(dest)
    assert.equals('snap', retry:failed(here, 'x').kind)
  end)

  describe('unreachable memory', function()
    it('remembers a place until it expires', function()
      local list = pathRetry.remember({}, dest, 100, 50)
      assert.equals(1, #pathRetry.active(list, 120))
      assert.equals(0, #pathRetry.active(list, 151))
      assert.equals(0, #list, 'expired entries are pruned')
    end)

    it('matches a nearby destination, not a far one', function()
      local points = { { x = 5000, y = 6000, z = 0 } }
      assert.is_true(pathRetry.isUnreachable(points, { x = 5100, y = 6100, z = 0 }))
      assert.is_false(pathRetry.isUnreachable(points, { x = 9000, y = 6000, z = 0 }))
      assert.is_false(pathRetry.isUnreachable({}, dest))
      assert.is_false(pathRetry.isUnreachable(nil, dest))
    end)

    it('blocks a command list that begins by walking there', function()
      local points = { { x = 5000, y = 6000, z = 0 } }
      assert.is_true(pathRetry.blocksCommands({ { type = 'move', dest = dest } }, points))
      assert.is_false(pathRetry.blocksCommands({ { type = 'move', dest = { x = 0, y = 0, z = 0 } } }, points))
      assert.is_false(pathRetry.blocksCommands({ { type = 'rest' } }, points))
      assert.is_false(pathRetry.blocksCommands({ { type = 'move', dest = dest } }, {}))
    end)

    it('is bounded', function()
      local list = {}
      for i = 1, 40 do pathRetry.remember(list, { x = i * 1000, y = 0, z = 0 }, 0, 100) end
      assert.is_true(#list <= 16)
    end)
  end)
end)

describe('executor move recovery', function()
  local mocks = require('tests.mocks.openmw')
  local executorMod = require('scripts.runtime.executor')
  local configMod = require('scripts.idle.config')
  local util = require('scripts.idle.util')
  local cfg = configMod.new()

  local function withEnv(spec, fn)
    local env = mocks.install(spec)
    local ok, err = pcall(fn, env)
    mocks.uninstall()
    if not ok then error(err, 0) end
  end

  --- A nav port whose answers the test controls: `blocked(from, to)` -> true = "no path".
  local function nav(blocked)
    local port = { calls = 0 }
    port.findPath = function(from, to)
      port.calls = port.calls + 1
      if blocked(from, to) then return false, nil end
      return true, { { x = to.x, y = to.y, z = to.z } }
    end
    return port
  end

  local FAR = { x = 0, y = 4000, z = 0 }
  local ELSEWHERE = { x = 3000, y = 0, z = 0 }

  --- Run the executor for `seconds` of sim time in 0.25 s frames; the character does not move.
  local function run(ex, from, seconds, step)
    local now = from
    for _ = 1, math.floor(seconds / (step or 0.25)) do
      now = now + (step or 0.25)
      ex:update(step or 0.25, now)
    end
    return now
  end

  local function logged(ex, needle)
    for _, entry in ipairs(ex.actions) do
      if entry.message:find(needle, 1, true) then return true end
    end
    return false
  end

  it('does not wedge on a route that can never be found (the 11279-failures bug)', function()
    withEnv({ position = { x = 0, y = 0, z = 0 }, rotation = 0 }, function(env)
      local port = nav(function() return true end)
      local ex = executorMod.new(env, cfg, { nav = port })
      ex:submit({ { type = 'move', dest = FAR } })
      ex:update(0.1, 0)
      local now = run(ex, 0, 40)
      assert.is_false(ex:isMoving(), 'a walk that cannot succeed must end')
      assert.is_true(logged(ex, 'gave up'))
      -- bounded: the old bug made one findPath call per frame forever
      assert.is_true(port.calls < 60, 'findPath was called ' .. port.calls .. ' times')
      assert.is_true(now > 0)
    end)
  end)

  it('retries with a straight-line steer before giving up', function()
    withEnv({ position = { x = 0, y = 0, z = 0 }, rotation = 0 }, function(env)
      local ex = executorMod.new(env, cfg, { nav = nav(function() return true end) })
      ex:submit({ { type = 'move', dest = FAR } })
      ex:update(0.1, 0)
      assert.is_true(ex:isMoving(), 'a failed path starts a retry, not a failure')
      assert.is_true(logged(ex, 'straight'))
      assert.equals(1, env.self.controls.movement, 'it walks at the destination (facing north)')
    end)
  end)

  it('a hop to a destination that works is taken after the straight line stalls', function()
    withEnv({ position = { x = 0, y = 0, z = 0 }, rotation = 0 }, function(env)
      -- the real destination cannot be pathed from the origin; anywhere else is fine
      local port = nav(function(from, to)
        return to.x == FAR.x and to.y == FAR.y and from.x == 0 and from.y == 0
      end)
      local ex = executorMod.new(env, cfg, { nav = port })
      ex:submit({ { type = 'move', dest = FAR } })
      ex:update(0.1, 0)
      local now = run(ex, 0, 4)               -- straight line stalls (the character is wedged)
      assert.is_true(logged(ex, 'sidestepping'), 'then it sidesteps')
      local hop = ex.route.target
      assert.is_true(math.abs(hop.x) + math.abs(hop.y) >= 300)
      -- land on the hop: it carries on to the REAL destination, which now paths
      env.self.position.x, env.self.position.y = hop.x, hop.y
      ex:update(0.1, now + 0.5)
      assert.is_true(ex:isMoving())
      assert.equals(FAR.y, ex.route.target.y)
    end)
  end)

  it('abandons a route that makes no progress, and retries it differently', function()
    withEnv({ position = { x = 0, y = 0, z = 0 }, rotation = 0 }, function(env)
      local ex = executorMod.new(env, cfg, { nav = nav(function() return false end) })
      ex:submit({ { type = 'move', dest = FAR } })
      ex:update(0.1, 0)
      assert.is_true(ex.route:isActive())
      run(ex, 0, 20, 0.5)                     -- standing still for 20 s
      assert.is_true(logged(ex, 'Retrying'), 'stuck must trigger a retry')
    end)
  end)

  it('a NEW move replaces the walk in flight', function()
    withEnv({ position = { x = 0, y = 0, z = 0 }, rotation = 0 }, function(env)
      local ex = executorMod.new(env, cfg, { nav = nav(function() return false end) })
      ex:submit({ { type = 'move', dest = FAR } })
      ex:update(0.1, 0)
      assert.equals(FAR.y, ex.route.target.y)
      ex:submit({ { type = 'move', dest = ELSEWHERE } })
      ex:update(0.1, 0.2)
      assert.equals(ELSEWHERE.x, ex.route.target.x)
      -- the SAME order again is not a new walk
      local before = ex.route.repaths
      ex:submit({ { type = 'move', dest = ELSEWHERE } })
      ex:update(0.1, 0.4)
      assert.equals(ELSEWHERE.x, ex.route.target.x)
      assert.equals(before, ex.route.repaths)
    end)
  end)

  it('a new move replaces a straight-line retry too', function()
    withEnv({ position = { x = 0, y = 0, z = 0 }, rotation = 0 }, function(env)
      local ex = executorMod.new(env, cfg, {
        nav = nav(function(_, to) return to.y == FAR.y end) })
      ex:submit({ { type = 'move', dest = FAR } })
      ex:update(0.1, 0)
      assert.equals('straight', ex.rec.mode)
      ex:submit({ { type = 'move', dest = ELSEWHERE } })
      ex:update(0.1, 0.2)
      assert.equals('route', ex.rec.mode)
      assert.equals(ELSEWHERE.x, ex.route.target.x)
    end)
  end)

  it('remembers where it gave up, refuses the same walk, and tells the director', function()
    withEnv({ position = { x = 0, y = 0, z = 0 }, rotation = 0 }, function(env)
      local ex = executorMod.new(env, cfg, { nav = nav(function() return true end) })
      ex:submit({ { type = 'move', dest = FAR } })
      ex:update(0.1, 0)
      local now = run(ex, 0, 40)
      local list = ex:unreachableList(now)
      assert.equals(1, #list)
      assert.equals(FAR.y, list[1].y)

      ex:submit({ { type = 'move', dest = { x = 50, y = FAR.y + 40, z = 0 } } })
      ex:update(0.1, now + 1)
      assert.is_false(ex:isMoving(), 'no second ladder for the same place')
      assert.is_true(logged(ex, 'recently found unreachable'))

      -- ... until it is forgotten
      assert.equals(0, #ex:unreachableList(now + 1000))
    end)
  end)

  it('arrives normally when nothing goes wrong (no retry noise)', function()
    withEnv({ position = { x = 0, y = 0, z = 0 }, rotation = 0 }, function(env)
      local ex = executorMod.new(env, cfg, { nav = nav(function() return false end) })
      ex:submit({ { type = 'move', dest = { x = 0, y = 300, z = 0 } } })
      ex:update(0.1, 0)
      env.self.position.y = 300
      ex:update(0.1, 0.2)
      assert.is_false(ex:isMoving())
      assert.is_false(logged(ex, 'Retrying'))
      assert.equals(0, #ex:unreachableList(1))
    end)
  end)

  it('the straight-line stage arrives and pops the move', function()
    withEnv({ position = { x = 0, y = 0, z = 0 }, rotation = 0 }, function(env)
      local ex = executorMod.new(env, cfg, { nav = nav(function() return true end) })
      ex:submit({ { type = 'move', dest = { x = 0, y = 300, z = 0 } }, { type = 'rest' } })
      ex:update(0.1, 0)
      assert.equals('straight', ex.rec.mode)
      env.self.position.y = 280
      ex:update(0.1, 1)
      assert.is_false(ex:isMoving())
      assert.is_nil(ex.rec)
    end)
  end)

  it('does not throw near a door when the rotation is engine userdata', function()
    if type(newproxy) ~= 'function' then return end
    withEnv({ position = { x = 0, y = 0, z = 0 }, rotation = 0 }, function(env)
      env.self.rotation = newproxy(true)
      env.self.object.rotation = nil
      env.nearby = env.nearby or {}
      env.nearby.doors = { { position = { x = 0, y = 60, z = 0 }, id = 'door' } }
      local ex = executorMod.new(env, cfg, { nav = nav(function() return false end) })
      ex:submit({ { type = 'move', dest = { x = 0, y = 500, z = 0 } } })
      local ok, err = pcall(function() ex:update(0.1, 0); ex:update(0.1, 0.2) end)
      assert.is_true(ok, tostring(err))
    end)
  end)

  describe('director', function()
    local directorMod = require('scripts.idle.director')
    local classes = require('tests.fixtures.classes')
    local states = require('tests.fixtures.states')
    local pathRetry = require('scripts.idle.pathRetry')

    local function tickIn(director, unreachable)
      local player = states.warrior({ position = { x = -900, y = -53900, z = 0 }, cell = { isExterior = true } })
      return director:tick(1, { player = player, world = { opportunities = {}, enemies = 0, unreachable = unreachable } })
    end

    local function firstMove(result)
      for _, command in ipairs(result.commands) do
        if command.type == 'move' then return command end
      end
    end

    it('heads for town from the wilderness, and stops asking once that walk was given up on', function()
      local d = directorMod.new({ classDef = classes.warrior })
      local result = tickIn(d)
      local move = firstMove(result)
      assert.is_not_nil(move, 'the wilderness should produce a walk toward a town (goal ' .. tostring(result.goal) .. ')')

      local d2 = directorMod.new({ classDef = classes.warrior })
      local blocked = tickIn(d2, { { x = move.dest.x, y = move.dest.y, z = move.dest.z } })
      local again = firstMove(blocked)
      assert.is_false(again ~= nil and pathRetry.isUnreachable({ move.dest }, again.dest),
        'the same walk must not be planned again')
    end)
  end)
end)

describe('idle.cellLabel', function()
  local cellLabel = require('scripts.idle.cellLabel')
  local settlement = require('scripts.idle.settlement')

  it('uses the name when there is one', function()
    assert.equals('Pelagiad', cellLabel.label({ name = 'Pelagiad', isExterior = true }))
  end)

  it('describes an unnamed exterior cell by region and grid instead of "nil"', function()
    local label = cellLabel.label({ name = '', region = 'ascadianisles', gridX = -2, gridY = -9, isExterior = true })
    assert.equals('ascadianisles (-2, -9)', label)
    assert.equals('Wilderness (3, 4)', cellLabel.label({ gridX = 3, gridY = 4, isExterior = true }))
    assert.equals('Wilderness', cellLabel.label({ isExterior = true }))
  end)

  it('labels an unnamed interior, and never returns nil', function()
    assert.equals('Interior', cellLabel.label({ name = '', isExterior = false }))
    assert.equals('unknown', cellLabel.label(nil))
    assert.equals('unknown', cellLabel.label(42))
  end)

  it('reads engine-style userdata cells', function()
    if type(newproxy) ~= 'function' then return end   -- Lua 5.4 has no userdata factory
    local cell = newproxy(true)
    getmetatable(cell).__index = { name = 'Pelagiad', isExterior = true, gridX = -2, gridY = -9 }
    assert.equals('Pelagiad', cellLabel.label(cell))
    local view = cellLabel.view(cell)
    assert.equals('Pelagiad', view.name)
    assert.equals(-2, view.gridX)
  end)

  it('feeds settlement.classify, so arrival notifications fire for a named exterior', function()
    local view = cellLabel.view({ name = 'Pelagiad', isExterior = true })
    assert.equals('settlement', settlement.classify(view))
    assert.is_true((settlement.arrived({ name = '', isExterior = true }, view)))
    local wild = cellLabel.view({ name = '', region = 'ascadianisles', gridX = 1, gridY = 1, isExterior = true })
    assert.equals('wilderness', settlement.classify(wild))
  end)
  it('forgets give-ups near a place the player explicitly ordered a walk to', function()
    local pathRetry = require('scripts.idle.pathRetry')
    local list = pathRetry.remember({}, { x = 100, y = 100, z = 0 }, 0)
    list = pathRetry.remember(list, { x = 5000, y = 0, z = 0 }, 0)
    assert.equals(1, pathRetry.forget(list, { x = 150, y = 120, z = 0 }))
    assert.equals(1, #list)
    assert.is_false(pathRetry.isUnreachable(pathRetry.active(list, 1), { x = 100, y = 100, z = 0 }))
    assert.is_true(pathRetry.isUnreachable(pathRetry.active(list, 1), { x = 5000, y = 0, z = 0 }))
  end)
end)
