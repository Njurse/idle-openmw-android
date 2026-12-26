-- scripts/runtime/chargenLink.lua
-- PLAYER-side half of character generation. The player script cannot call the fork's
-- setCharacter (global-only), so it validates the sheet here and sends IdleOpenMW_Chargen to
-- scripts/idleChargen.lua; the reply (IdleOpenMW_ChargenApplied) lands in `onApplied`.
--
-- It holds the small state the app payload shows: the last result, so the UI can say "applied"
-- or print the engine's reason it was refused.

local chargen = require('scripts.idle.chargen')

local M = {}
M.__index = M

--- @param env  { core }    the player script's openmw.core
--- @param hooks { log = fn(text, kind), closeModes = fn() }  closeModes drops native chargen windows
function M.new(env, hooks)
  return setmetatable({ env = env, hooks = hooks or {}, pending = false, last = nil, requests = 0 }, M)
end

local function say(self, text, kind)
  if self.hooks.log then pcall(self.hooks.log, text, kind) end
end

--- Validate and send. `finish` also ends the engine's character generation (a real new game).
--- @return boolean ok, string message
function M:request(sheet, finish)
  local clean, errors = chargen.validate(sheet)
  if not clean then
    local msg = table.concat(errors, '; ')
    self.last = { ok = false, errors = errors }
    say(self, 'Character refused: ' .. msg, 'bad')
    return false, msg
  end
  local core = self.env and self.env.core
  if not (core and type(core.sendGlobalEvent) == 'function') then
    say(self, 'No global event channel: cannot create the character', 'bad')
    return false, 'no global event channel'
  end
  local ok, err = pcall(core.sendGlobalEvent, 'IdleOpenMW_Chargen', { sheet = clean, finish = finish == true })
  if not ok then
    say(self, 'The character request was refused: ' .. tostring(err), 'bad')
    return false, tostring(err)
  end
  self.pending, self.requests, self.sheet = true, self.requests + 1, clean
  say(self, 'Creating ' .. chargen.summary(clean).line, 'info')
  return true, 'sent'
end

--- The global script's reply.
function M:onApplied(event)
  event = event or {}
  self.pending = false
  self.last = { ok = event.ok == true, errors = event.errors, summary = event.summary,
                mismatches = event.mismatches, finished = event.finished }
  if event.ok then
    say(self, 'Character created: ' .. tostring(event.summary), 'good')
    if event.finished and self.hooks.closeModes then pcall(self.hooks.closeModes) end
  else
    say(self, 'Character FAILED: ' .. table.concat(event.errors or { '?' }, '; '), 'bad')
  end
end

--- A flat table for the app payload (strings/booleans only).
function M:status()
  local last = self.last
  return {
    pending = self.pending,
    requests = self.requests,
    ok = last and last.ok or nil,
    summary = last and last.summary or nil,
    error = last and last.errors and last.errors[1] or nil,
    finished = last and last.finished or nil,
  }
end

return M
