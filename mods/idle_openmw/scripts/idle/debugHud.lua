-- scripts/idle/debugHud.lua
-- PURE: what the small in-game debug card says. The real HUD is the Android app; this
-- overlay exists so a desktop run (or a test) can still see what the director is doing.
--
-- No engine, no clock. Plain tables in, an array of { text, role } out. The renderer
-- (scripts/debugOverlay.lua) maps `role` to a colour through scripts/idle/theme.lua.

local util = require('scripts.idle.util')

local M = {}

--- ASCII-only text bar, e.g. bar(0.5, 10) -> "#####-----".
function M.bar(fraction, width)
  width = math.max(0, math.floor(tonumber(width) or 10))
  local f = tonumber(fraction) or 0
  if f ~= f then f = 0 end -- NaN
  f = util.clamp(f, 0, 1)
  local filled = math.floor(f * width + 0.5)
  return string.rep('#', filled) .. string.rep('-', width - filled)
end

local function percent(fraction)
  local f = tonumber(fraction)
  if not f or f ~= f then return '--' end
  return math.floor(util.clamp(f, 0, 1) * 100 + 0.5) .. '%'
end

local function number(value)
  local n = tonumber(value)
  if not n then return '?' end
  return util.formatNumber(n)
end

--- The newest feed line (scripts/idle/feed.lua), else the newest log message, or nil.
--- Both are oldest-first.
local function newestLog(panel, status)
  local feed = type(panel.feed) == 'table' and panel.feed or nil
  local newest = feed and feed[#feed]
  if type(newest) == 'table' and type(newest.text) == 'string' and newest.text ~= '' then
    return newest.text
  end
  local log = (type(panel.log) == 'table' and panel.log)
    or (type(status.log) == 'table' and status.log) or nil
  local last = log and log[#log]
  if type(last) == 'table' then last = last.message end
  if last == nil or last == '' then return nil end
  return tostring(last)
end

--- @param panel table|nil  the director panel (panel.status, panel.log, panel.mode)
--- @param narration string|nil  the live narration line
--- @return table[] lines  { { text = string, role = string }, ... }
function M.lines(panel, narration)
  panel = type(panel) == 'table' and panel or {}
  local status = type(panel.status) == 'table' and panel.status or {}
  local player = type(panel.player) == 'table' and panel.player or {}

  local lines = {}
  lines[#lines + 1] = { text = tostring(status.goal or 'idle'), role = 'mode' } -- header
  lines[#lines + 1] = { text = tostring(status.reason or ''), role = 'log' }    -- dim
  lines[#lines + 1] = {
    text = ('HP %s  MP %s  FT %s'):format(percent(status.healthFraction),
      percent(status.magickaFraction), percent(status.fatigueFraction)),
    role = 'pools',
  }
  lines[#lines + 1] = {
    text = ('gold %s  lvl %s  mode %s'):format(
      number(status.gold or player.gold),
      tostring(status.level or player.level or '?'),
      tostring(panel.mode or status.mode or 'auto')),
    role = 'gold',
  }
  lines[#lines + 1] = { text = newestLog(panel, status) or 'starting up', role = 'goal' }

  if type(narration) == 'string' and narration ~= '' then
    lines[#lines + 1] = { text = narration, role = 'goal' }
  end
  return lines
end

--- The one-line form shown when the card is collapsed.
function M.summary(panel)
  local lines = M.lines(panel, nil)
  return lines[1].text .. '  ' .. lines[3].text
end

return M
