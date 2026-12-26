-- tests/spec/conversation_spec.lua
-- The conversation the app shows, and the rule that keeps the Dialogue window open for it.
describe('idle.conversation', function()
  local conversation = require('scripts.idle.conversation')
  local appPayload = require('scripts.idle.appPayload')
  local guard = require('scripts.idle.dialogueGuard')

  local function opened()
    local c = conversation.new()
    conversation.tick(c, true)
    conversation.observe(c, { kind = 'greeting', recordId = 'hello' },
      { npc = 'Arrille', text = 'Welcome, outlander.', services = { 'Barter' } })
    return c
  end

  it('is inactive until the engine speaks, and projects as just { active = false }', function()
    local c = conversation.new()
    assert.is_false(conversation.project(c, {}).active)
  end)

  it('carries the NPC, their line and their services into the projection', function()
    local p = conversation.project(opened(), {})
    assert.is_true(p.active)
    assert.equals('Arrille', p.npc)
    assert.equals('Welcome, outlander.', p.text)
    assert.equals('Barter', p.services[1])
  end)

  it('lists topics heard in this conversation first, then the known ones, without duplicates', function()
    local c = opened()
    conversation.observe(c, { kind = 'topic', recordId = 'latest rumors' }, { text = 'Ask around.' })
    local p = conversation.project(c, { { topic = 'background' }, { topic = 'latest rumors' } })
    assert.equals('latest rumors', p.topics[1].name)
    assert.is_true(p.topics[1].seen)
    assert.equals('background', p.topics[2].name)
    assert.is_false(p.topics[2].seen)
    assert.equals(2, #p.topics)
  end)

  it('keeps the topic list bounded', function()
    local known = {}
    for i = 1, 200 do known[i] = { topic = ('topic %03d'):format(i) } end
    assert.equals(conversation.MAX_TOPICS, #conversation.project(opened(), known).topics)
  end)

  it('says whether topics can really be selected', function()
    assert.is_false(conversation.project(opened(), {}).wired)
    assert.is_true(conversation.project(opened(), {}, true).wired)
  end)

  describe('the hold', function()
    it('only holds once the app has announced its view', function()
      local c = opened()
      assert.is_false(conversation.holding(c))
      conversation.touch(c)
      assert.is_true(conversation.holding(c))
    end)

    it('is given up after a minute of no taps, and a tap restarts the clock', function()
      local c = opened()
      conversation.touch(c)
      for _ = 1, conversation.IDLE_FRAMES - 1 do conversation.tick(c, true) end
      assert.is_true(conversation.holding(c))
      conversation.requestTopic(c, 'background')
      for _ = 1, conversation.IDLE_FRAMES - 1 do conversation.tick(c, true) end
      assert.is_true(conversation.holding(c))
      conversation.tick(c, true)
      assert.is_false(conversation.holding(c))
    end)

    it('ends with Goodbye and with the window closing', function()
      local c = opened()
      conversation.touch(c)
      conversation.goodbye(c)
      assert.is_false(conversation.holding(c))
      conversation.touch(c)
      conversation.tick(c, false)
      assert.is_false(c.active)
      assert.is_false(conversation.holding(c))
    end)

    it('stops the dialogue guard closing the window while held, and not otherwise', function()
      local g = guard.new()
      for _ = 1, 20 do
        assert.is_nil(guard.step(g, { 'Dialogue' }, { frames = 10, hold = true }))
      end
      local closed
      for _ = 1, 10 do closed = guard.step(g, { 'Dialogue' }, { frames = 10, hold = false }) or closed end
      assert.equals('close', closed)
    end)
  end)

  describe('a tapped topic', function()
    it('is recorded as pending, and cleared when the engine answers it', function()
      local c = opened()
      assert.equals('background', conversation.requestTopic(c, 'background'))
      assert.equals('background', conversation.project(c, {}).pending)
      conversation.observe(c, { kind = 'topic', recordId = 'background' }, { text = 'I am a nobody.' })
      assert.equals('', conversation.project(c, {}).pending)
    end)

    it('is refused with a reason when there is nothing to ask', function()
      assert.is_nil((conversation.requestTopic(conversation.new(), 'background')))
      local topic, why = conversation.requestTopic(opened(), '')
      assert.is_nil(topic)
      assert.is_true(why ~= nil)
    end)
  end)

  describe('the app payload', function()
    it('projects the conversation section, and an idle one as inactive', function()
      assert.is_false(appPayload.project({}).conversation.active)
      local p = appPayload.project({ conversation = conversation.project(opened(), {}, true) })
      assert.is_true(p.conversation.active)
      assert.is_true(p.conversation.wired)
      assert.equals('Arrille', p.conversation.npc)
    end)

    it('drops anything malformed rather than passing it on', function()
      local p = appPayload.project({ conversation = { active = true, topics = { 5, { name = '' }, { name = 'ok' } },
        services = { 1, 'Barter' } } })
      assert.equals(1, #p.conversation.topics)
      assert.equals('ok', p.conversation.topics[1].name)
      assert.equals(1, #p.conversation.services)
    end)

    it('parses topic, goodbye and converse commands', function()
      local topic = appPayload.command('{"command":"topic","topic":"latest rumors"}')
      assert.equals('topic', topic.action)
      assert.equals('latest rumors', topic.payload.topic)
      assert.equals('goodbye', appPayload.command('{"command":"goodbye"}').action)
      assert.equals('converse', appPayload.command('{"command":"converse"}').action)
    end)

    it('refuses a topic command with no usable topic', function()
      local entry, reason = appPayload.command('{"command":"topic"}')
      assert.is_nil(entry)
      assert.is_true(reason ~= nil)
      assert.is_nil((appPayload.command('{"command":"topic","topic":7}')))
    end)
  end)
end)
