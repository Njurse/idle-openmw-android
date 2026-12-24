-- scripts/idle/heartbeat.lua
-- One log line for the dev heartbeat: what the director is DOING, not just the ui report.
--
-- PURE. `status` is Director:status() and `player` is snapshot.player; either may be nil
-- (before the first snapshot), in which case the missing fields print as '?'.

local M = {}

local function fmt(value, digits)
  if type(value) ~= 'number' then return '?' end
  return string.format('%.' .. (digits or 0) .. 'f', value)
end

--- "heartbeat goal=explore hp=0.85 pos=(4060,4096,846) top=explore:0.5,idle:0.1 acting=true"
function M.line(status, player)
  status = status or {}
  player = player or {}
  local pos = player.position
  local where = type(pos) == 'table'
    and ('(' .. fmt(pos.x) .. ',' .. fmt(pos.y) .. ',' .. fmt(pos.z) .. ')') or '?'
  local top = {}
  for _, entry in ipairs(status.topGoals or {}) do
    top[#top + 1] = tostring(entry.id) .. ':' .. fmt(entry.score, 2)
  end
  return ('heartbeat goal=%s hp=%s pos=%s top=%s acting=%s'):format(
    tostring(status.goal or '?'), fmt(status.healthFraction, 2), where,
    #top > 0 and table.concat(top, ',') or '-', tostring(status.acting == true))
end

return M
