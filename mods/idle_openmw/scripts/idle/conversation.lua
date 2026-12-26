-- scripts/idle/conversation.lua
-- The conversation the app shows while the engine's Dialogue window is open. PURE.
--
-- WHAT IS AND IS NOT POSSIBLE (docs/dialogue.md, re-checked against mwlua for this module):
--   * OBSERVABLE: the engine sends a DialogueResponse event for every line an NPC speaks
--     ({actor, type, recordId, infoId}); core.dialogue.<store>.records[recordId].infos[].text is the
--     line itself (dialoguebindings.cpp). So "what the NPC just said" can be shown.
--   * NOT POSSIBLE: Lua has no way to SELECT a topic. A tapped topic is therefore recorded
--     (`pending`) and shown, but the engine's own window is what really answers. The app says so.
--
-- WHY A HOLD. The Dialogue window pauses the world, and idleDirector closes it after ~8 s so a
-- talk goal can never freeze the game (dialogueGuard.lua). While the APP is showing this view the
-- close must wait, or the panel would vanish under the player's thumb. The app announces itself with
-- the `converse` command and every tap `touch`es; the hold ends on Goodbye or after IDLE_FRAMES with
-- no tap. Frames, not seconds: the world is paused, so dt is 0 (same reason as dialogueGuard).

local M = {}

M.IDLE_FRAMES = 3600   -- about a minute at 60 fps with no tap: the hold is given up
M.MAX_TOPICS = 40

function M.new()
  return {
    active = false,    -- the engine's Dialogue window is open
    npc = '',
    text = '',         -- the NPC's latest spoken line
    kind = '',         -- greeting | topic | persuasion | ...
    services = {},     -- ordered list of service names the NPC offers
    seen = {},         -- topic -> true, spoken about in THIS conversation
    pending = nil,     -- the last topic the player tapped in the app
    viewed = false,    -- the app announced its conversation view (the hold is wanted)
    idle = 0,          -- frames since the app last touched it
  }
end

local function reset(c)
  c.active, c.npc, c.text, c.kind = false, '', '', ''
  c.services, c.seen, c.pending = {}, {}, nil
  c.viewed, c.idle = false, 0
end

--- The services an NPC offers as an ordered list. `flags` is worldsense's name -> boolean set.
function M.serviceList(flags, order)
  local out = {}
  if type(flags) ~= 'table' then return out end
  for _, key in ipairs(order or {}) do
    if flags[key] == true then out[#out + 1] = key end
  end
  return out
end

--- A DialogueResponse arrived. `info` = { npc?, text?, services? } is whatever the runtime could
--- read; every field is optional because the engine may not give a name or a line.
--- @param event table { kind, recordId }  (scripts/idle/dialogue.lua parse() result)
function M.observe(c, event, info)
  if type(event) ~= 'table' then return c end
  info = type(info) == 'table' and info or {}
  if not c.active then reset(c); c.active = true end
  if type(info.npc) == 'string' and info.npc ~= '' then c.npc = info.npc end
  if type(info.services) == 'table' then c.services = info.services end
  if type(info.text) == 'string' and info.text ~= '' then
    c.text, c.kind = info.text, tostring(event.kind or '')
  end
  if event.kind == 'topic' and type(event.recordId) == 'string' then
    c.seen[event.recordId] = true
    if c.pending == event.recordId then c.pending = nil end
  end
  return c
end

--- Once per frame. `inDialogue` is whether the engine's mode stack holds a Dialogue window.
--- The conversation ends the moment the window does.
function M.tick(c, inDialogue)
  if not inDialogue then
    if c.active or c.viewed then reset(c) end
    return c
  end
  if not c.active then c.active = true end
  if c.viewed then c.idle = c.idle + 1 end
  return c
end

--- True while the dialogue guard must NOT close the window.
function M.holding(c)
  return c.active and c.viewed and c.idle < M.IDLE_FRAMES
end

--- The app is showing its conversation view (or a tap happened): keep the window open.
function M.touch(c)
  c.viewed, c.idle = true, 0
  return c
end

--- The app tapped a topic. Returns the topic name, or nil and why.
function M.requestTopic(c, topic)
  if type(topic) ~= 'string' or topic == '' then return nil, 'no topic named' end
  if #topic > 64 then return nil, 'topic name too long' end
  if not c.active then return nil, 'no conversation is open' end
  M.touch(c)
  c.pending = topic
  return topic
end

--- Goodbye. The caller closes the window; this drops the hold so nothing keeps it open.
function M.goodbye(c)
  c.viewed, c.idle = false, 0
  return c
end

--- The payload section. `known` is { { topic = name }, ... }: the engine's own list when `wired`
--- (engine patch 0007), else the player's journal topics (a superset: the NPC may not know them all).
--- Topics heard in this conversation come first (they are the ones the NPC demonstrably has).
function M.project(c, known, wired)
  if not (c and c.active) then return { active = false } end
  local topics, listed = {}, {}
  local heard = {}
  for name in pairs(c.seen) do heard[#heard + 1] = name end
  table.sort(heard)
  for _, name in ipairs(heard) do
    topics[#topics + 1] = { name = name, seen = true }
    listed[name] = true
  end
  local rest = {}
  for _, entry in ipairs(type(known) == 'table' and known or {}) do
    local name = type(entry) == 'table' and entry.topic or nil
    if type(name) == 'string' and name ~= '' and not listed[name] then
      rest[#rest + 1] = name
      listed[name] = true
    end
  end
  table.sort(rest)
  for _, name in ipairs(rest) do
    if #topics >= M.MAX_TOPICS then break end
    topics[#topics + 1] = { name = name, seen = false }
  end
  return {
    active = true,
    npc = c.npc,
    text = c.text,
    kind = c.kind,
    topics = topics,
    services = c.services,
    pending = c.pending or '',
    wired = wired == true,
    holding = M.holding(c),
  }
end

return M
