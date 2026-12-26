-- scripts/idle/appPayload.lua
-- What the native Android app is told, and what it may ask for.
--
-- WHY THIS IS PURE AND SEPARATE
-- The app draws; the mod judges (docs/app-ui.md: "the app should never re-derive judgement from raw
-- numbers"). So the schema is decided HERE, in a module with no engine access and a spec, rather
-- than in Java or in a renderer: a field the app reads but the mod never sends is a blank line on a
-- phone, and Java is the worst place in this project to discover one.
--
-- Two directions, both in this file because they are two halves of one contract:
--   M.project(panel)  -> the table the app is sent, serialised by scripts/idle/json.lua
--   M.command(text)   -> the verb a tapped button means, or nil plus a reason
--
-- Anything the app cannot express is refused loudly (nil, reason) rather than quietly ignored.
--
-- Pure: no engine, no I/O. The panel table is the same one the console renders (director panel()),
-- so the two surfaces can never disagree about what the game is doing.

local appInventory = require('scripts.idle.appInventory')

local M = {}

--- Bumped when the shape changes in a way the app must notice. The app is not required to check it,
--- but the number is in every payload so a debugging session can say which side is stale.
M.VERSION = 3

--- The app's buttons -> the mod's own verbs.
---
--- `attack` and `flee` are new directives (scripts/idle/directive.lua); everything else already
--- existed. The value is a directive id, not an engine call -- the app never gets to name an engine
--- action, only an intent.
---
--- 'sneak' is ABSENT ON PURPOSE, and this was found by checking rather than assuming: app-ui.md lists
--- a Sneak button, but this mod has no sneak goal or action -- the word appears in the code only as a
--- SKILL name -- and a directive id whose goal does not exist is a silent no-op. So the button stays
--- (the design asks for it) and the command is REFUSED with a reason the app logs, which is the
--- difference between "not built yet" and "broken".
M.COMMANDS = {
  wait = 'wait',
  go_town = 'go_town',
  roam = 'roam',
  talk = 'talk',
  attack = 'attack',
  flee = 'flee',
  rest = 'rest',
  -- the inventory tile is the app's own screen now; this id still opens the ENGINE's window for
  -- a host (the desktop console) that has no native one
  inventory = 'launch',
  -- outfit verbs (scripts/idle/appInventory.lua): the app's inventory screen
  equip = 'equip',
  unequip = 'unequip',
  unpin = 'unpin',
  journal = 'launch',
  magic = 'launch',
  map = 'launch',
  -- the conversation view (scripts/idle/conversation.lua): the app is showing it / tapped a topic /
  -- said goodbye. Verbs of their own, because an unknown id would be a silent no-op in the director.
  converse = 'converse',
  topic = 'topic',
  goodbye = 'goodbye',
  -- the app's character-creation screen confirmed a sheet (scripts/idle/chargen.lua)
  chargen = 'chargen',
}

--- The engine window a launcher button opens. `mode` is what ACTIONS.launch needs and `window` is
--- the tab inside that mode (see M.LAUNCHERS in uiModel.lua, whose names these must match).
M.WINDOWS = {
  inventory = { mode = 'Interface' },
  journal = { mode = 'Journal' },
  magic = { mode = 'SpellBuying' },
  map = { mode = 'Interface', window = 'Map' },
}

local function number(value, places)
  if type(value) ~= 'number' then return nil end
  if value ~= value or value == math.huge or value == -math.huge then return nil end
  local factor = 10 ^ (places or 0)
  return math.floor(value * factor + 0.5) / factor
end

--- A 0..1 pool fraction. Anything unusable becomes 0 rather than nil: an absent bar reads as
--- "empty", which is honest, while a nil would serialise as a missing key and leave the app's last
--- value on screen -- a stale bar that looks live.
local function fraction(value)
  local n = number(value, 3)
  if not n then return 0 end
  if n < 0 then return 0 end
  if n > 1 then return 1 end
  return n
end

local function text(value)
  if value == nil then return '' end
  return tostring(value)
end

--- The panel table -> the app's schema. Tolerant of a partial panel: every field is optional, so a
--- half-built report still produces something honest instead of throwing on a phone.
function M.project(panel)
  if type(panel) ~= 'table' then panel = {} end
  local status = type(panel.status) == 'table' and panel.status or {}
  local player = type(panel.player) == 'table' and panel.player or {}

  local payload = {
    version = M.VERSION,
    goal = text(panel.goal ~= nil and panel.goal or 'idle'),
    goalReason = text(panel.goalReason ~= nil and panel.goalReason or panel.reason),
    mode = text(panel.mode or 'auto'),
    -- panel.phase is the lifecycle table ({ id, label }); the app wants the id and the label.
    phase = text(type(panel.phase) == 'table' and (panel.phase.id or 'world') or panel.phase or 'world'),
    phaseLabel = text(type(panel.phase) == 'table' and panel.phase.label or nil),
    -- The engine's top UI mode (e.g. ChargenName) and its kind, so the app can swap its
    -- button strip for the screen the engine is actually asking about.
    screen = text(type(panel.ui) == 'table' and panel.ui.mode or nil),
    screenKind = text(type(panel.ui) == 'table' and panel.ui.kind or 'world'),
    cell = text(panel.cell),
    player = {
      gold = number(player.gold),
      level = number(player.level),
    },
    status = {
      healthFraction = fraction(status.healthFraction),
      magickaFraction = fraction(status.magickaFraction),
      fatigueFraction = fraction(status.fatigueFraction),
    },
  }

  local load = type(player.encumbrance) == 'table' and player.encumbrance or nil
  if load then
    payload.player.encumbrance = { current = number(load.current), max = number(load.max) }
  end

  -- What is carried and what is worn, for the app's own inventory screen.
  payload.inventory = appInventory.project(panel.inventory, panel.pinnedSlots)

  -- The last log line, so the app has something to say about what just happened. Only the newest:
  -- the app's panel is a status surface, not the Log screen (docs/app-ui.md).
  local log = panel.log
  if type(log) == 'table' and #log > 0 then
    local last = log[#log]
    if type(last) == 'table' then
      payload.lastLog = { time = number(last.time, 1), message = text(last.message) }
    end
  end

  -- The activity feed (scripts/idle/feed.lua): the last few things that happened, oldest first.
  -- The app draws the newest three; `lastLog` above stays for hosts that predate it.
  payload.feed = {}
  if type(panel.feed) == 'table' then
    local first = math.max(1, #panel.feed - 5)
    for i = first, #panel.feed do
      local entry = panel.feed[i]
      if type(entry) == 'table' and type(entry.text) == 'string' and entry.text ~= '' then
        payload.feed[#payload.feed + 1] = {
          message = text(entry.text),
          level = text(entry.level or 'info'),
          time = number(entry.time, 1),
        }
      end
    end
  end

  payload.conversation = M.projectConversation(panel.conversation)

  return payload
end

--- The conversation section, defensively copied: strings stay strings, lists stay lists, and an
--- absent conversation is `{ active = false }` so the app never has to test for nil.
function M.projectConversation(c)
  if type(c) ~= 'table' or c.active ~= true then return { active = false } end
  local out = {
    active = true,
    npc = text(c.npc),
    text = text(c.text),
    kind = text(c.kind),
    pending = text(c.pending),
    -- true only when this engine build can really select topics (engine patch 0007)
    wired = c.wired == true,
    holding = c.holding == true,
    topics = {},
    services = {},
  }
  if type(c.topics) == 'table' then
    for _, entry in ipairs(c.topics) do
      if type(entry) == 'table' and type(entry.name) == 'string' and entry.name ~= '' then
        out.topics[#out.topics + 1] = { name = entry.name, seen = entry.seen == true }
      end
    end
  end
  if type(c.services) == 'table' then
    for _, name in ipairs(c.services) do
      if type(name) == 'string' and name ~= '' then out.services[#out.services + 1] = name end
    end
  end
  return out
end

--- A line from the app -> a verb the director understands, or nil and why not.
--- @return table|nil entry with .action (+ .payload), or nil
--- @return string|nil reason when it was refused
function M.command(text_)
  if type(text_) ~= 'string' or text_ == '' then
    return nil, 'empty command'
  end

  local json = require('scripts.idle.json')
  local ok, decoded = pcall(json.decode, text_)
  if not ok or type(decoded) ~= 'table' then
    return nil, 'unreadable command: ' .. tostring(text_)
  end

  local id = decoded.command
  if type(id) ~= 'string' or id == '' then
    return nil, 'command has no name'
  end

  local verb = M.COMMANDS[id]
  if not verb then
    return nil, 'unknown command: ' .. id
  end

  if appInventory.isVerb(id) then
    local checked, why = appInventory.checkPayload(id, decoded.payload)
    if not checked then return nil, why end
    return { id = id, action = verb, payload = checked }
  end

  if id == 'topic' then
    local topic = decoded.topic
    if type(topic) ~= 'string' or topic == '' or #topic > 64 then
      return nil, 'topic command names no usable topic'
    end
    return { id = id, action = verb, payload = { topic = topic } }
  end

  local window = M.WINDOWS[id]
  if window then
    return {
      id = id,
      action = 'launch',
      payload = { mode = window.mode, window = window.window, id = 'open_' .. id },
    }
  end

  -- A payload the app attached (a favourite spell, a destination) is passed through untouched: the
  -- director is what validates it, not this module.
  return { id = id, action = verb, payload = decoded.payload }
end

return M
