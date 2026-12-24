-- scripts/idle/questLog.lua
-- Watches the journal's quests from one snapshot to the next.
--
-- The mod cannot drive dialogue (docs/limitations.md 1.2), so it cannot "do" a quest
-- itself. What it CAN do is notice when the story moves -- a quest starts, advances or
-- finishes -- and when it has stopped moving, which is exactly when an idle player wants
-- to be told "your character is stuck at <quest>, point them somewhere".
--
-- Input is snapshot.player.quests, the list scripts/runtime/observer.lua builds:
--   { { id = 'a1_1_findspymaster', stage = 10, started = true, finished = false }, ... }
-- Pure: no engine, no I/O. State is a plain table so it can be saved.

local M = {}

M.MOMENTUM_SECONDS = 300      -- a quest moved this recently => the next lead is probably close
M.STALL_SECONDS = 1800        -- nothing moved for this long => worth telling the player

function M.new()
  return { stages = nil, lastAdvanceAt = nil, advances = 0, stalledReported = false, active = {} }
end

--- Feed one snapshot. Returns the events it saw:
---   { { kind = 'started'|'advanced'|'finished', id, from, to }, ... }  sorted by id.
--- The first snapshot only sets the baseline (a loaded save is not a burst of "started").
function M.observe(log, quests, now)
  -- An empty read after a non-empty one is a failed read, not every quest finishing at once.
  if log.stages and next(log.stages) ~= nil and #(quests or {}) == 0 then return {} end
  local seen, active = {}, {}
  for _, quest in ipairs(quests or {}) do
    if quest.id ~= nil then
      seen[tostring(quest.id)] = quest.stage or 0
      if not quest.finished then active[#active + 1] = { id = tostring(quest.id), stage = quest.stage or 0 } end
    end
  end
  table.sort(active, function(a, b) return a.id < b.id end)
  log.active = active

  local events = {}
  if log.stages then
    local ids = {}
    for id in pairs(seen) do ids[#ids + 1] = id end
    table.sort(ids)
    for _, id in ipairs(ids) do
      local before, after = log.stages[id], seen[id]
      if before == nil then
        events[#events + 1] = { kind = 'started', id = id, from = nil, to = after }
      elseif after > before then
        events[#events + 1] = { kind = 'advanced', id = id, from = before, to = after }
      end
    end
    -- a quest that was active and is now gone from the active list has finished
    for id in pairs(log.stages) do
      if seen[id] == nil then
        events[#events + 1] = { kind = 'finished', id = id, from = log.stages[id], to = nil }
      end
    end
    table.sort(events, function(a, b)
      if a.id ~= b.id then return a.id < b.id end
      return a.kind < b.kind
    end)
  end
  log.stages = seen

  if #events > 0 then
    log.lastAdvanceAt = now
    log.advances = log.advances + #events
    log.stalledReported = false
  elseif log.lastAdvanceAt == nil then
    log.lastAdvanceAt = now         -- start the stall clock when we first see the journal
  end
  return events
end

--- 0..1: how recently the story moved (1 right after, 0 once MOMENTUM_SECONDS has passed).
function M.momentum(log, now)
  if not log.lastAdvanceAt or (log.advances or 0) == 0 then return 0 end
  local age = now - log.lastAdvanceAt
  if age >= M.MOMENTUM_SECONDS then return 0 end
  return 1 - age / M.MOMENTUM_SECONDS
end

--- Is there an open quest that has not moved for STALL_SECONDS? Reports it ONCE per stall,
--- returning the quest that has been open longest in id order (deterministic), else nil.
function M.checkStalled(log, now, stallSeconds)
  if log.stalledReported or #log.active == 0 or not log.lastAdvanceAt then return nil end
  if now - log.lastAdvanceAt < (stallSeconds or M.STALL_SECONDS) then return nil end
  log.stalledReported = true
  return log.active[1]
end

function M.serialize(log)
  return { stages = log.stages, advances = log.advances }
end

--- Restore. The stages are kept, so a quest that moved while the game was closed shows up as
--- "advanced" on the first snapshot; the stall clock restarts.
function M.load(log, data)
  if type(data) ~= 'table' then return log end
  log.stages = data.stages
  log.advances = data.advances or 0
  log.lastAdvanceAt = nil
  return log
end

return M
