-- scripts/idle/simSpeed.lua
-- Testing-only: run the simulation faster than real time. PURE (parsing and clamping only).
--
-- The engine call is `openmw.world.setSimulationTimeScale(scale)`, GLOBAL scripts only
-- (worldbindings.cpp:87); it takes effect through the engine's action queue, floors at 0
-- (datetimemanager.cpp:244) and resets to 1.0 on every new game / load (datetimemanager.cpp:61),
-- so nothing here is ever persisted. scripts/idleWarden.lua applies it; `speed <n>` in
-- dev_command.txt asks for it.

local M = {}

M.MIN = 0.1
M.MAX = 10        -- above this the physics step per frame is too large to trust (measured: docs/status.md)

--- Parse the argument of `speed <n>` (also accepts "4x"). Returns a number or nil.
function M.parse(text)
  if type(text) ~= 'string' then return nil end
  local number = text:match('^%s*([%d%.]+)%s*x?%s*$')
  return tonumber(number)
end

--- Clamp to the sane range.
function M.clamp(scale)
  if type(scale) ~= 'number' or scale ~= scale then return nil end
  return math.max(M.MIN, math.min(M.MAX, scale))
end

return M
