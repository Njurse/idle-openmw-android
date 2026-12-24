-- scripts/debugOverlay.lua
-- PLAYER script: the small in-game debug overlay. The real HUD is the Android app
-- (tools/android/apk); this only exists so desktop runs show what the director is doing.
--
--   .omwscripts declares:  PLAYER: scripts/debugOverlay.lua
--
--   * a translucent status card, top-left (lines from scripts/idle/debugHud.lua);
--     tap it to collapse to one line and back
--   * the narration line, centred along the bottom (visible even during chargen)
--   * a full-screen transparent layer BELOW the card: tap the world to walk there
--     (docs/tap-to-move.md)
--
-- Geometry is scripts/idle/debugLayout.lua, text is debugHud.lua; both pure and tested.
-- Elements are root elements: Element:update() does not refresh child layouts.

local engine = require('scripts.runtime.engine')
local debugHud = require('scripts.idle.debugHud')
local debugLayout = require('scripts.idle.debugLayout')
local themeMod = require('scripts.idle.theme')
local narrationMod = require('scripts.idle.narration')
local feedMod = require('scripts.idle.feed')

local ui = engine.ui()
local engines = engine.util()
local async = engine.async()
local interfaces = engine.interfaces()

local REFRESH_SECONDS = 0.5

local state = {
  disabled = false, built = false, hidden = false, collapsed = false,
  since = REFRESH_SECONDS, layout = nil, theme = nil, tapToMove = true,
  tap = nil, card = nil, lines = {}, narrationRows = {}, feedKey = nil,
}

local function idle() return interfaces and interfaces.IdleOpenMW end

local function template(name)
  local mwui = interfaces and interfaces.MWUI
  local t = mwui and mwui.templates
  return t and t[name] or nil
end

local function vec2(x, y) return engines.vector2(math.floor(x), math.floor(y)) end

local function colour(c)
  c = c or themeMod.FALLBACK
  if not (type(c.r) == 'number' and (c.r + c.g + c.b) > 0) then c = themeMod.FALLBACK end
  if c.r > 1 or c.g > 1 or c.b > 1 then c = { r = c.r / 255, g = c.g / 255, b = c.b / 255 } end
  return engines.color.rgb(c.r, c.g, c.b)
end

local function usable()
  return not state.disabled and ui ~= nil and ui.create ~= nil and ui.TYPE ~= nil
    and engines ~= nil and engines.vector2 ~= nil
end

--- Create a root element. `async:callback` is a METHOD (a dot call throws).
local function create(o)
  local props = {
    position = vec2(o.x, o.y), size = vec2(o.width, o.height),
    text = o.text or '', textSize = math.max(8, math.floor(o.size or 13)),
    textColor = o.color, ignorePointerEvents = o.passthrough or nil,
  }
  for _, key in ipairs({ 'wordWrap', 'multiline', 'autoSize', 'textAlignH', 'textAlignV',
    'textShadow' }) do
    if o[key] ~= nil then props[key] = o[key] end
  end
  local layout = { layer = 'HUD', props = props }
  local t = o.template and template(o.template)
  if t then layout.template = t else layout.type = o.type or ui.TYPE.Text end
  if async and type(async.callback) == 'function' then
    layout.events = {}
    if o.onTap then layout.events.mouseClick = async:callback(o.onTap) end
    -- mouseRelease is the event that carries a position (widget.cpp:566)
    if o.onRelease then layout.events.mouseRelease = async:callback(o.onRelease) end
  end
  return ui.create(layout, { noWarnUnused = true })
end

local function setText(element, text)
  if not element then return end
  element.layout.props.text = text or ''
  element:update()
end

local function destroy(element)
  if element and not element.destroyed and element.destroy then element:destroy() end
end

local function destroyCard()
  destroy(state.tap); destroy(state.card)
  for _, element in ipairs(state.lines) do destroy(element) end
  state.tap, state.card, state.lines, state.built = nil, nil, {}, false
end

--- A tap on the world: hand the screen point to the runtime, which raycasts and decides.
--- Taps that land on the card are ignored (the card toggles collapse instead).
local function onGameTap(event)
  local api = idle()
  local p = event and event.position
  if not (api and type(api.act) == 'function' and p) then return end
  if state.layout and debugLayout.contains(state.layout.card, p.x, p.y) then return end
  pcall(api.act, 'walk_to', { x = p.x, y = p.y })
end

local function onCardTap()
  state.collapsed = not state.collapsed
  destroyCard()
  state.since = REFRESH_SECONDS
end

local function loadTheme(cfg)
  local core = engine.core()
  local getGmst = nil
  if core and type(core.getGMST) == 'function' then
    getGmst = function(name)
      local ok, value = pcall(core.getGMST, name)
      if ok then return value end
    end
  end
  state.theme = themeMod.load(cfg and cfg.ui and cfg.ui.theme, getGmst)
end

local function readConfig()
  local api = idle()
  if api and type(api.getConfig) == 'function' then
    local ok, value = pcall(api.getConfig)
    if ok and type(value) ~= 'nil' then return value end
  end
  return {}
end

local function screenSize()
  if ui.screenSize then
    local ok, size = pcall(ui.screenSize)
    if ok then return size end
  end
end

local function build()
  local cfg = readConfig()
  if not state.theme then loadTheme(cfg) end
  state.layout = debugLayout.compute(screenSize(), cfg)
  local L = state.layout
  state.tapToMove = not (cfg.ui and cfg.ui.tapToMove == false)

  -- tap layer first, so the card sits on top of it
  state.tap = create({ x = 0, y = 0, width = L.width, height = L.height, size = 10,
    type = ui.TYPE.Widget, passthrough = not state.tapToMove, onRelease = onGameTap })

  local count = state.collapsed and 1 or 6
  local lineHeight = math.floor(13 * 1.4 * L.textScale)
  local pad = math.floor(8 * L.scale)
  local height = state.collapsed and (lineHeight + pad * 2) or L.card.height
  L.card.height = height
  state.card = create({ x = L.card.x, y = L.card.y, width = L.card.width, height = height,
    size = 10, type = ui.TYPE.Window, template = 'boxTransparentThick', onTap = onCardTap })
  for i = 1, count do
    state.lines[i] = create({
      x = L.card.x + pad, y = L.card.y + pad + (i - 1) * lineHeight,
      width = L.card.width - pad * 2, height = lineHeight,
      size = (i == 1 and 15 or 13) * L.textScale, color = colour(), template = 'textNormal',
      passthrough = true,
    })
  end
  state.built = true
end

local function render()
  local api = idle()
  local panel = nil
  if api and type(api.panel) == 'function' then
    local ok, value = pcall(api.panel)
    if ok then panel = value end
  end
  local lines
  if state.collapsed then
    lines = { { text = debugHud.summary(panel), role = 'mode' } }
  else
    lines = debugHud.lines(panel, nil)
  end
  for i, element in ipairs(state.lines) do
    local line = lines[i]
    setText(element, line and line.text or '')
    if line then
      element.layout.props.textColor = colour(themeMod.colour(state.theme, line.role))
      element:update()
    end
  end
  -- tap layer must not swallow input while the human drives (MANUAL)
  local mode = panel and panel.mode
  local ignore = not (state.tapToMove and mode ~= 'manual')
  if state.tap and state.tap.layout.props.ignorePointerEvents ~= ignore then
    state.tap.layout.props.ignorePointerEvents = ignore
    state.tap:update()
  end
end

--- How many feed lines the box shows. Older ones are dimmer, the newest is cream.
local FEED_ROWS = 3
--- Brightness of each row slot from the top (oldest) to the bottom (newest).
local ROW_DIM = { 0.55, 0.78, 1.0 }

local function destroyNarration()
  for _, element in ipairs(state.narrationRows) do destroy(element) end
  state.narrationRows, state.feedKey = {}, nil
end

--- The activity feed (scripts/idle/feed.lua) is shown even while the card is hidden
--- (character creation): the last few lines, the newest on the bottom row.
local function updateNarration()
  local api = idle()
  if not (api and type(api.narration) == 'function') then return end
  local ok, headline = pcall(api.narration)
  if not ok then return end
  local entries = {}
  if type(api.feed) == 'function' then
    local okFeed, got = pcall(api.feed, FEED_ROWS)
    if okFeed and type(got) == 'table' then entries = got end
  end
  local rows = feedMod.rows(entries, narrationMod.sanitize(headline), FEED_ROWS)
  local parts = {}
  for _, row in ipairs(rows) do parts[#parts + 1] = row.text end
  local key = table.concat(parts, '\n')
  if key == state.feedKey and #state.narrationRows > 0 then return end

  local cfg = readConfig()
  if not state.theme then loadTheme(cfg) end
  local L = debugLayout.compute(screenSize(), cfg)
  local r = L.narration
  local rowHeight = math.floor(r.height / FEED_ROWS)
  -- Rebuild the rows: a handful of small text elements, and this only runs when the text changed.
  destroyNarration()
  state.feedKey = key
  for i, row in ipairs(rows) do
    -- bottom-anchored: the newest row is the lowest, a short feed leaves the top empty
    local slot = FEED_ROWS - (#rows - i)
    local dim = ROW_DIM[slot] or 1.0
    local c = themeMod.FALLBACK
    -- cream scaled toward black: the dimmer rows recede without needing an alpha property
    local scaled = { r = c.r * dim, g = c.g * dim, b = c.b * dim }
    state.narrationRows[#state.narrationRows + 1] = create({
      x = r.x, y = r.y + (slot - 1) * rowHeight, width = r.width, height = rowHeight,
      text = row.text, size = 16 * L.textScale, color = colour(scaled), passthrough = true,
      wordWrap = true, multiline = true, autoSize = false, textShadow = true,
      textAlignH = ui.ALIGNMENT and ui.ALIGNMENT.Center or nil,
      textAlignV = ui.ALIGNMENT and ui.ALIGNMENT.Start or nil,
    })
  end
end

local function cardWanted()
  local api = idle()
  if not api or type(api.phase) ~= 'function' then return true end
  local ok, phase = pcall(api.phase)
  return not ok or phase == nil or phase == 'world'
end

--- On Android the native shell is the HUD; this overlay stands down entirely.
local function androidShellOwnsUi()
  local ok, package = pcall(require, 'openmw.android')
  if not ok or type(package) ~= 'table' or type(package.available) ~= 'function' then return false end
  local okAvail, value = pcall(package.available)
  return okAvail and value == true
end

local function update(dt)
  if state.disabled then return end
  if not usable() then state.disabled = true return end
  if androidShellOwnsUi() then
    pcall(destroyCard); pcall(destroyNarration)
    state.disabled = true
    print('[IdleOpenMW] android shell attached; debug overlay stands down')
    return
  end
  local ok, err = pcall(function()
    updateNarration()
    if not cardWanted() then
      if not state.hidden then destroyCard(); state.hidden = true end
      return
    end
    state.hidden = false
    if not state.built then build() end
    state.since = state.since + (dt or 0)
    if state.since >= REFRESH_SECONDS then
      state.since = 0
      render()
    end
  end)
  if not ok then
    state.disabled = true
    print('[IdleOpenMW] debug overlay disabled: ' .. tostring(err))
  end
end

--- The handler is onViewportResized(width, height); onResolutionChanged does not exist.
local function onViewportResized()
  if not state.disabled then pcall(destroyCard) end
end

return { engineHandlers = { onUpdate = update, onViewportResized = onViewportResized } }
