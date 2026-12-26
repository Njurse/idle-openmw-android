-- scripts/idle/survivalState.lua
-- Builds the input scripts/idle/survival.lua decides on, and keeps the short health history the
-- "how fast am I dying" estimate needs. PURE: plain tables in, plain tables out.

local survival = require('scripts.idle.survival')

local M = {}

M.WINDOW = 4          -- seconds of health history the drop rate is measured over

function M.new() return { history = {}, lastActionAt = nil } end

--- Health lost per second over the recent window (0 when not falling).
function M.dropPerSecond(state, now)
  local first, last
  for _, sample in ipairs(state.history) do
    if now - sample.t <= M.WINDOW then
      first = first or sample
      last = sample
    end
  end
  if not first or last.t <= first.t then return 0 end
  local drop = (first.h - last.h) / (last.t - first.t)
  return drop > 0 and drop or 0
end

--- Record this tick's health and return the survival decision (or nil).
--- @param state table from M.new
--- @param view table  statCrunch view (healthFraction, magickaFraction)
--- @param snapshot table  { player = { inventory, spells }, world = { danger } }
--- @param now number
--- @param healBelow number|nil  the stance's retreat fraction, when it has one
function M.decide(state, view, snapshot, now, healBelow)
  local hf = view and view.healthFraction
  if type(hf) ~= 'number' then return nil end
  local history = state.history
  history[#history + 1] = { t = now, h = hf }
  while #history > 0 and now - history[1].t > M.WINDOW do table.remove(history, 1) end

  local player = (snapshot and snapshot.player) or {}
  local world = (snapshot and snapshot.world) or {}
  local decision = survival.decide({
    healthFraction = hf,
    magicka = type(player.magicka) == 'table' and player.magicka.current or nil,
    dropPerSecond = M.dropPerSecond(state, now),
    danger = world.danger or 0,
    inventory = player.inventory,
    spells = player.spells,
    lastActionAt = state.lastActionAt,
    now = now,
    healBelow = healBelow,
  })
  if decision and survival.commands(decision)[1] then state.lastActionAt = now end
  return decision
end

return M
