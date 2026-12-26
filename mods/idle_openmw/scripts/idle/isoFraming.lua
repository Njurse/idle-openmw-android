-- scripts/idle/isoFraming.lua
-- How far back to put the isometric camera, and where to aim it, so the character appears at a
-- chosen SIZE on screen in whatever viewport the engine is drawing into.
--
-- WHY: the old preset used a fixed distance (650) tuned by eye on a 16:9 desktop window. The
-- Android shell draws the game into the TOP THIRD of a portrait phone (about 1080x780, aspect
-- ~1.4:1, docs/android.md "Still open here"), so the same distance gives a different picture.
-- Perspective makes the relationship exact, so compute it instead of eyeballing it.
--
-- THE MATHS
--   OpenMW's field of view is VERTICAL: `viewportToWorldVector` scales y by tan(fov/2) and x by
--   aspect * tan(fov/2) (apps/openmw/mwlua/camerabindings.cpp, viewportToWorldVector). So at a
--   distance d the viewport is  2 * d * tan(fov/2)  world units tall.
--   A character `charHeight` units tall seen from `pitch` degrees above the horizon projects to
--   about  charHeight*cos(pitch) + charDepth*sin(pitch)  (the upright body foreshortens, the
--   footprint opens up). Setting that equal to  fraction * viewportHeight  gives d.
--   To put the character BELOW the middle of the picture (Diablo style: you want to see where
--   they are going), aim the camera `anchor * viewportHeight` ABOVE them along the camera's
--   screen-up vector: up = (sin(yaw)*sin(pitch), cos(yaw)*sin(pitch), cos(pitch)).
--
-- PURE: plain numbers in, plain tables out. No openmw.* here.

local M = {}

M.DEFAULT_FOV = math.rad(60)       -- the engine's stock `field of view` setting (degrees: 60)
M.DEFAULT_ASPECT = 16 / 9
M.DEFAULT_FRACTION = 0.14          -- character height as a fraction of viewport height
M.DEFAULT_ANCHOR = 0.08            -- how far BELOW centre the character sits (fraction of height)
M.CHAR_HEIGHT = 128                -- a humanoid, engine units (Morrowind: ~ 128 for a Dunmer male)
M.CHAR_DEPTH = 40                  -- footprint front-to-back
M.MIN_VISIBLE_WIDTH = 700          -- never frame so tight that less than this much world is visible
M.MIN_FRACTION, M.MAX_FRACTION = 0.04, 0.6
M.MAX_ANCHOR = 0.35                -- keep the character on screen

local function num(v, fallback)
  if type(v) == 'number' and v == v and v ~= math.huge and v ~= -math.huge then return v end
  return fallback
end

local function clamp(v, lo, hi)
  if v < lo then return lo end
  if v > hi then return hi end
  return v
end

--- Aspect from a viewport table `{ width, height }` (or `{ x, y }` as a Vector2 reads);
--- 16:9 when unknown or degenerate.
function M.aspect(viewport)
  if type(viewport) ~= 'table' then return M.DEFAULT_ASPECT end
  local w = num(viewport.width, num(viewport.x, nil))
  local h = num(viewport.height, num(viewport.y, nil))
  if not (w and h) or w <= 0 or h <= 0 then return M.DEFAULT_ASPECT end
  return w / h
end

--- Screen-up vector of a camera with this Lua yaw/pitch (unit length, never points down).
function M.screenUp(yaw, pitch)
  local s, c = math.sin(pitch), math.cos(pitch)
  return { x = math.sin(yaw) * s, y = math.cos(yaw) * s, z = c }
end

--- Compute the framing.
--- @param p { viewport?, aspect?, fov?, pitch, yaw?, fraction?, anchor?, charHeight?, charDepth?,
---            minVisibleWidth? }
--- @return { distance, offset = {x,y,z}, aspect, fraction, anchor, viewHeight, viewWidth, hfov }
---   `offset` is added to the look-at point (isoFollow.position's `offset`).
function M.frame(p)
  p = p or {}
  local aspect = num(p.aspect, nil) or M.aspect(p.viewport)
  if aspect <= 0 then aspect = M.DEFAULT_ASPECT end
  local fov = clamp(num(p.fov, M.DEFAULT_FOV), math.rad(20), math.rad(140))
  local pitch = clamp(num(p.pitch, math.rad(45)), math.rad(5), math.rad(85))
  local yaw = num(p.yaw, math.rad(45))
  local fraction = clamp(num(p.fraction, M.DEFAULT_FRACTION), M.MIN_FRACTION, M.MAX_FRACTION)
  local anchor = clamp(num(p.anchor, M.DEFAULT_ANCHOR), 0, M.MAX_ANCHOR)

  local tanHalf = math.tan(fov / 2)
  local projected = num(p.charHeight, M.CHAR_HEIGHT) * math.cos(pitch)
    + num(p.charDepth, M.CHAR_DEPTH) * math.sin(pitch)
  local distance = projected / (2 * fraction * tanHalf)

  -- A very narrow viewport (aspect < ~1) would otherwise show a slit of world: back off until
  -- at least `minVisibleWidth` units fit across, even if the character ends up a little smaller.
  local minWidth = num(p.minVisibleWidth, M.MIN_VISIBLE_WIDTH)
  local widthAt = 2 * distance * tanHalf * aspect
  if widthAt < minWidth then distance = minWidth / (2 * tanHalf * aspect) end

  local viewHeight = 2 * distance * tanHalf
  local up = M.screenUp(yaw, pitch)
  local shift = anchor * viewHeight
  return {
    distance = distance,
    offset = { x = up.x * shift, y = up.y * shift, z = up.z * shift },
    aspect = aspect,
    fraction = projected / viewHeight,   -- what was actually achieved (the width floor can change it)
    anchor = anchor,
    viewHeight = viewHeight,
    viewWidth = viewHeight * aspect,
    hfov = 2 * math.atan(tanHalf * aspect),
  }
end

return M
