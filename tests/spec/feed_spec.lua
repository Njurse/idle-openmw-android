-- tests/spec/feed_spec.lua
-- The activity feed (scripts/idle/feed.lua): goal changes, health crossings and activity-log
-- entries become a short ring of present-tense lines. No file, no engine.

describe('idle.feed', function()
  local function same(expected, actual)
    assert.equals(table.concat(expected, ' | '), table.concat(actual, ' | '))
  end
  local feedMod = require('scripts.idle.feed')

  local function world(goal, health, reason)
    return { phase = 'world', goal = goal, reason = reason, healthFraction = health or 1 }
  end

  local function texts(feed, n)
    local out = {}
    for _, e in ipairs(feed:recent(n)) do out[#out + 1] = e.text end
    return out
  end

  describe('goal lines', function()
    it('announces a goal change as a sentence, once', function()
      local feed = feedMod.new()
      feed:observe(world('explore'), {}, 1)
      feed:observe(world('explore'), {}, 2)
      feed:observe(world('rest'), {}, 3)
      same({ 'Exploring', 'Resting' }, texts(feed))
    end)

    it('adds the reason for fights, not for quiet goals', function()
      local feed = feedMod.new()
      feed:observe(world('fight', 1, '2 hostiles'), {}, 1)
      feed:observe(world('rest', 1, 'tired'), {}, 2)
      same({ 'Fighting (2 hostiles)', 'Resting' }, texts(feed))
    end)

    it('makes an unknown goal id readable', function()
      assert.equals('Doing bake bread', feedMod.goalLine('bake_bread'))
    end)

    it('says nothing about goals while the world is not acting (character creation)', function()
      local feed = feedMod.new()
      feed:observe({ phase = 'chargen', goal = 'idle' }, {}, 1)
      assert.is_nil(feed:headline())
    end)
  end)

  describe('health', function()
    it('warns once per downward crossing, and again after recovering', function()
      local feed = feedMod.new()
      feed:observe(world('idle', 1), {}, 1)
      feed:observe(world('idle', 0.45), {}, 2)
      feed:observe(world('idle', 0.40), {}, 3) -- still low: no repeat
      feed:observe(world('idle', 0.2), {}, 4)
      feed:observe(world('idle', 0.9), {}, 5)
      feed:observe(world('idle', 0.3), {}, 6)
      local all = feed:recent()
      local warns, bads = {}, {}
      for _, e in ipairs(all) do
        if e.level == 'warn' then warns[#warns + 1] = e.text end
        if e.level == 'bad' then bads[#bads + 1] = e.text end
      end
      same({ 'Health low (45%)', 'Health low (30%)' }, warns)
      same({ 'Health critical (20%)' }, bads)
    end)

    it('does not announce a low start: only a drop is news', function()
      local feed = feedMod.new()
      feed:observe(world('idle', 0.3), {}, 1)
      for _, e in ipairs(feed:recent()) do assert.is_nil(e.text:find('Health', 1, true)) end
    end)
  end)

  describe('activity log', function()
    local function entry(seq, message, level)
      return { seq = seq, message = message, level = level, time = seq * 10 }
    end

    it('takes each entry once, with its level', function()
      local feed = feedMod.new()
      local log = { entry(1, 'Sold junk', 'good'), entry(2, 'Bitten by a rat', 'bad') }
      feed:observe({ phase = 'chargen' }, log, 5)
      feed:observe({ phase = 'chargen' }, log, 6)
      local got = feed:recent()
      assert.equals(2, #got)
      assert.equals('good', got[1].level)
      assert.equals('bad', got[2].level)
      assert.equals(20, got[2].time)
    end)

    it('picks up only entries newer than it has seen', function()
      local feed = feedMod.new()
      feed:observe({ phase = 'chargen' }, { entry(1, 'a') }, 1)
      feed:observe({ phase = 'chargen' }, { entry(1, 'a'), entry(2, 'b') }, 2)
      same({ 'a', 'b' }, texts(feed))
    end)

    it('starts over when the log does (a load restarts its sequence)', function()
      local feed = feedMod.new()
      feed:observe({ phase = 'chargen' }, { entry(7, 'old') }, 1)
      feed:observe({ phase = 'chargen' }, { entry(1, 'fresh') }, 2)
      assert.equals('fresh', feed:headline())
    end)
  end)

  describe('ring', function()
    it('drops identical consecutive text', function()
      local feed = feedMod.new()
      assert.is_true(feed:add('same', 'info', 1))
      assert.is_false(feed:add('same', 'info', 2))
      assert.equals(1, #feed:recent())
    end)

    it('keeps only the newest `limit`, oldest first', function()
      local feed = feedMod.new(6)
      for i = 1, 9 do feed:add('line ' .. i, 'info', i) end
      local got = texts(feed)
      assert.equals(6, #got)
      assert.equals('line 4', got[1])
      assert.equals('line 9', got[6])
      same({ 'line 8', 'line 9' }, texts(feed, 2))
    end)

    it('headline is the newest text, nil when empty', function()
      local feed = feedMod.new()
      assert.is_nil(feed:headline())
      feed:add('one'); feed:add('two')
      assert.equals('two', feed:headline())
    end)

    it('recent returns copies', function()
      local feed = feedMod.new()
      feed:add('x')
      feed:recent()[1].text = 'changed'
      assert.equals('x', feed:headline())
    end)
  end)

  describe('rows', function()
    it('marks the newest row and dims the rest', function()
      local rows = feedMod.rows({ { text = 'a' }, { text = 'b' }, { text = 'c' } }, 'c', 3)
      assert.equals('older', rows[1].role)
      assert.equals('newest', rows[3].role)
    end)

    it('lets a prefixed headline stand in for the newest line', function()
      local rows = feedMod.rows({ { text = 'a' }, { text = 'Exploring' } }, 'PAUSED -- Exploring', 3)
      assert.equals(2, #rows)
      assert.equals('PAUSED -- Exploring', rows[2].text)
    end)

    it('adds an unrelated headline (holding text) as the newest row', function()
      local rows = feedMod.rows({ { text = 'a' } }, 'Holding: chargen', 3)
      assert.equals('Holding: chargen', rows[#rows].text)
    end)

    it('limits to n rows', function()
      local entries = {}
      for i = 1, 6 do entries[i] = { text = 'l' .. i } end
      assert.equals(3, #feedMod.rows(entries, nil, 3))
    end)
  end)
end)
