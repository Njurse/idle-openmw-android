-- scripts/idle/feed.lua
-- The activity feed: the last few things the character did, as short present-tense lines.
--
-- WHY THIS EXISTS
-- ---------------
-- An idle game is watched in glances. The HUD needs "what is happening, and what just
-- happened" without reading a log. This module builds that from the mod's OWN events only:
--   * goal changes (the director's status.goal)       -> "Fighting (2 hostiles)"
--   * health crossing 50% / 25% (once per crossing)   -> "Health low (45%)"
--   * every new activityLog entry, with its level      -> "Sold junk for 32 gold"
-- It replaces the old `narration.txt` operator file: nothing outside the mod writes here.
--
-- PURE. No engine access, no clock: the caller passes `time`. Deterministic.

local M = {}

--- How many entries the ring keeps.
M.DEFAULT_LIMIT = 6

--- Health bands, lowest last. Crossing DOWN into a band emits one line; climbing back above
--- the top band re-arms it, so a second dip is reported again.
local LOW, CRITICAL = 0.5, 0.25

--- goal id -> sentence. Anything not listed is made readable from its id.
local GOAL_TEXT = {
  fight = 'Fighting',
  flee = 'Fleeing',
  survive = 'Fighting to survive',
  heal = 'Healing up',
  rest = 'Resting',
  explore = 'Exploring',
  idle = 'Waiting',
  talk = 'Talking',
  quest = 'Following a quest',
  shop = 'Shopping',
  sell_junk = 'Selling junk',
  gear = 'Changing gear',
  train = 'Training',
  travel = 'Travelling',
  seek_town = 'Walking to town',
  go_town = 'Walking to town',
  walk_to = 'Walking to a spot',
  manual = 'Under your control',
}

--- Goals whose reason is worth appending ("Fighting (2 hostiles, danger 0.20)").
local REASON_GOALS = { fight = true, flee = true, survive = true, heal = true }

local MAX_REASON = 48

local Feed = {}
Feed.__index = Feed

--- @param limit number|nil ring size (default 6)
function M.new(limit)
  return setmetatable({
    limit = limit or M.DEFAULT_LIMIT,
    entries = {},
    goal = nil,       -- last goal announced
    band = nil,       -- last health band: 'ok' | 'low' | 'critical'
    lastSeq = 0,      -- newest activityLog seq already taken
  }, Feed)
end

--- The sentence for a goal change.
--- @param goal string
--- @param reason string|nil
function M.goalLine(goal, reason)
  local base = GOAL_TEXT[goal]
  if not base then
    base = 'Doing ' .. tostring(goal):gsub('_', ' ')
  end
  if REASON_GOALS[goal] and type(reason) == 'string' and reason ~= ''
    and #reason <= MAX_REASON then
    return base .. ' (' .. reason .. ')'
  end
  return base
end

local function bandOf(fraction)
  if fraction <= CRITICAL then return 'critical' end
  if fraction <= LOW then return 'low' end
  return 'ok'
end

local RANK = { ok = 0, low = 1, critical = 2 }

--- Append one line unless it repeats the newest one exactly.
--- @return boolean added
function Feed:add(text, level, time)
  if type(text) ~= 'string' or text == '' then return false end
  local newest = self.entries[#self.entries]
  if newest and newest.text == text then return false end
  self.entries[#self.entries + 1] = { text = text, level = level or 'info', time = time or 0 }
  while #self.entries > self.limit do table.remove(self.entries, 1) end
  return true
end

--- Take in what the director knows right now. Cheap; call it on the director tick.
--- @param status table|nil director:status() (goal, reason, phase, healthFraction)
--- @param logEntries table[]|nil newest activityLog entries, oldest first ({seq, message, level, time})
--- @param time number|nil game-seconds
function Feed:observe(status, logEntries, time)
  status = type(status) == 'table' and status or {}
  local now = time or status.time or 0
  local acting = status.phase == nil or status.phase == 'world'

  -- Health: only meaningful in the world, and only on a downward crossing.
  local fraction = status.healthFraction
  if acting and type(fraction) == 'number' then
    local band = bandOf(fraction)
    if self.band and RANK[band] > RANK[self.band] then
      local pct = math.floor(fraction * 100 + 0.5)
      if band == 'critical' then
        self:add(('Health critical (%d%%)'):format(pct), 'bad', now)
      else
        self:add(('Health low (%d%%)'):format(pct), 'warn', now)
      end
    end
    self.band = band
  end

  -- Goal: announce a change, never a repeat. Held in chargen/menus (nothing is being decided).
  if acting and type(status.goal) == 'string' and status.goal ~= self.goal then
    self.goal = status.goal
    self:add(M.goalLine(status.goal, status.reason), 'info', now)
  end

  -- Log: each entry once, by seq. A smaller seq than we have seen means a fresh log (a load).
  if type(logEntries) == 'table' and #logEntries > 0 then
    local newest = logEntries[#logEntries]
    if type(newest) == 'table' and type(newest.seq) == 'number' and newest.seq < self.lastSeq then
      self.lastSeq = 0
    end
    for _, entry in ipairs(logEntries) do
      if type(entry) == 'table' and type(entry.seq) == 'number' and entry.seq > self.lastSeq then
        self.lastSeq = entry.seq
        self:add(tostring(entry.message or ''), entry.level, entry.time or now)
      end
    end
  end
end

--- The newest `n` entries, oldest first (newest LAST). Copies, so callers cannot edit the ring.
function Feed:recent(n)
  n = n or self.limit
  local out = {}
  for i = math.max(1, #self.entries - n + 1), #self.entries do
    local e = self.entries[i]
    out[#out + 1] = { text = e.text, level = e.level, time = e.time }
  end
  return out
end

--- The newest line's text, or nil when nothing has happened yet.
function Feed:headline()
  local newest = self.entries[#self.entries]
  return newest and newest.text or nil
end

function Feed:clear()
  self.entries, self.goal, self.band, self.lastSeq = {}, nil, nil, 0
end

--- Rows for a surface that shows a few lines: older ones dim, the newest bright.
--- `headline` is what the surface wants shown as the newest line (the mod's narration, which
--- may carry a "PAUSED --" prefix); when it is not the feed's own newest line it takes that
--- place and the feed's lines fill in above it.
--- @param entries table[] feed:recent(n), oldest first
--- @param headline string|nil
--- @param n number rows wanted
--- @return table[] rows oldest first: { text, level, role = 'older'|'newest' }
function M.rows(entries, headline, n)
  n = n or 3
  local list = {}
  for _, e in ipairs(type(entries) == 'table' and entries or {}) do
    list[#list + 1] = { text = e.text or e.message or '', level = e.level or 'info' }
  end
  if type(headline) == 'string' and headline ~= '' then
    local newest = list[#list]
    if newest and newest.text == headline then
      -- already the newest
    elseif newest and headline:sub(-#newest.text) == newest.text then
      -- a prefixed form of the newest ("PAUSED -- X"): show the prefixed one in its place
      list[#list].text = headline
    else
      list[#list + 1] = { text = headline, level = 'info' }
    end
  end
  local rows = {}
  for i = math.max(1, #list - n + 1), #list do
    local row = list[i]
    row.role = (i == #list) and 'newest' or 'older'
    rows[#rows + 1] = row
  end
  return rows
end

return M
