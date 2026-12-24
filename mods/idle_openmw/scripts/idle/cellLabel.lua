-- scripts/idle/cellLabel.lua
-- A human-readable name for a cell, for the UI report and notifications.
--
-- An EXTERIOR cell may have an empty name (wilderness cells are unnamed; only towns and the
-- like carry one), and a record that is not a plain table reads as nil under `type(x) == 'table'`.
-- So "cell nil" in the report did not mean "no cell" -- it meant the lookup asked the wrong
-- field of the wrong thing. This is the one place that decides what to call a cell.
--
--   name set                  -> the name                       "Pelagiad"
--   exterior, unnamed, region -> "<region> (x, y)"              "ascadianisles (-2, -9)"
--   exterior, unnamed         -> "Wilderness (x, y)"
--   interior, unnamed         -> "Interior"
--
-- PURE.

local util = require('scripts.idle.util')

local M = {}

local function text(value)
  if type(value) ~= 'string' then return nil end
  value = value:gsub('^%s+', ''):gsub('%s+$', '')
  if value == '' then return nil end
  return value
end

local function field(cell, key)
  local ok, value = pcall(function() return cell[key] end)
  if ok then return value end
  return nil
end

--- Copy the fields a label needs out of an engine cell (or a plain table), defensively.
--- @return table|nil { name, region, gridX, gridY, isExterior }
function M.describe(cell)
  if not util.isObject(cell) then return nil end
  local grid = function(key)
    local value = field(cell, key)
    return type(value) == 'number' and value or nil
  end
  local exterior = field(cell, 'isExterior')
  return {
    name = text(field(cell, 'name')),
    region = text(field(cell, 'region')),
    gridX = grid('gridX'),
    gridY = grid('gridY'),
    isExterior = exterior ~= false,
  }
end

--- @param cell table|userdata|nil  an engine cell, or the plain table `describe` returns
--- @return string
function M.label(cell)
  local d = M.describe(cell)
  if not d then return 'unknown' end
  if d.name then return d.name end
  if d.isExterior == false then return 'Interior' end
  local where = ''
  if d.gridX and d.gridY then where = (' (%d, %d)'):format(d.gridX, d.gridY) end
  return (d.region or 'Wilderness') .. where
end

--- `describe` plus the label, for the snapshot (nil when there is no cell).
function M.view(cell)
  local d = M.describe(cell)
  if d then d.label = M.label(d) end
  return d
end

return M
