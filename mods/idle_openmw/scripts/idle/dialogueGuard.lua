-- scripts/idle/dialogueGuard.lua
-- Close a Dialogue window the idle brain opened and nothing will ever close.
--
-- The `talk` goal walks up to someone and activates them, which opens the Dialogue window, and
-- Dialogue PAUSES the world. A paused world has dt = 0, so no goal timer ever runs and no goal
-- ever changes: the character stood in front of a guard for minutes. The only way out is to
-- close the window (ui.removeMode / setMode, see idleDirector.lua:uiClose).
--
-- PURE. Time cannot be dt (it is 0 while paused), so it is counted in FRAMES, which the engine
-- keeps calling regardless of pause.

local M = {}

M.DEFAULT_FRAMES = 480   -- about 8 s at 60 fps

function M.new() return { frames = 0 } end

local function hasDialogue(modes)
  if type(modes) ~= 'table' then return false end
  for _, mode in ipairs(modes) do
    if mode == 'Dialogue' then return true end
  end
  return false
end

--- Call once per frame.
--- @param guard table from M.new()
--- @param modes table|nil the UI mode stack (list of names)
--- @param opts table|nil { auto = boolean (false = the player has the controls), frames = number,
---   hold = boolean (the app is showing the conversation: never close; scripts/idle/conversation.lua) }
--- @return string|nil 'close' on the frame the window should be closed
function M.step(guard, modes, opts)
  opts = opts or {}
  if opts.auto == false or opts.hold == true or not hasDialogue(modes) then
    guard.frames = 0
    return nil
  end
  guard.frames = guard.frames + 1
  if guard.frames >= (opts.frames or M.DEFAULT_FRAMES) then
    guard.frames = 0
    return 'close'
  end
  return nil
end

return M
