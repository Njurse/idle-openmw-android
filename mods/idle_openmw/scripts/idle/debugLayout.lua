-- scripts/idle/debugLayout.lua
-- PURE geometry for the small debug overlay: a translucent card in the top-left corner and
-- the narration box centred along the bottom. Replaces the old full console layout.
--
-- Coordinates are OpenMW UI units, origin top-left (what ui.screenSize() uses).

local util = require('scripts.idle.util')

local M = {}

M.REFERENCE_HEIGHT = 1200
M.MIN_SCALE = 1.0
M.MAX_SCALE = 2.4
M.EDGE_MARGIN = 12

--- @param screen { x = width, y = height }|nil  ui.screenSize() verbatim
--- @param cfg table|nil  uses cfg.ui.textScale
function M.compute(screen, cfg)
  local uiCfg = type(cfg) == 'table' and type(cfg.ui) == 'table' and cfg.ui or {}
  local width = math.max(1, math.floor((screen and screen.x) or 720))
  local height = math.max(1, math.floor((screen and screen.y) or 1280))
  local portrait = height >= width

  local scale = util.clamp(height / M.REFERENCE_HEIGHT, M.MIN_SCALE, M.MAX_SCALE)
  local textScale = (uiCfg.textScale or 1) * scale
  local margin = math.floor(M.EDGE_MARGIN * scale)

  local cardWidth = math.floor(width * (portrait and 0.60 or 0.34))
  cardWidth = math.min(cardWidth, width - margin * 2)
  -- six lines of 13pt text at ~1.4 line height, plus padding; capped at 22% of the screen
  local wanted = math.floor((6 * 13 * 1.4 * textScale) + 2 * 8 * scale)
  local cardHeight = math.min(wanted, math.floor(height * 0.22))
  -- safe-area nudge so a notch does not cover the first line
  local top = math.max(margin, math.ceil(height * 0.03))

  local narrationHeight = math.floor(130 * scale)
  local narrationWidth = math.min(width - margin * 2, math.floor(width * 0.80))

  return {
    width = width,
    height = height,
    portrait = portrait,
    scale = scale,
    textScale = textScale,
    margin = margin,
    card = { x = margin, y = top, width = cardWidth, height = cardHeight },
    narration = {
      x = math.max(margin, math.floor((width - narrationWidth) / 2)),
      y = height - margin - narrationHeight,
      width = narrationWidth,
      height = narrationHeight,
    },
  }
end

--- Is a screen point inside a rect? Used so a tap on the card never reads as a world tap.
function M.contains(rect, x, y)
  return type(rect) == 'table' and type(x) == 'number' and type(y) == 'number'
    and x >= rect.x and x <= rect.x + rect.width
    and y >= rect.y and y <= rect.y + rect.height
end

return M
