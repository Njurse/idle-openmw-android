-- scripts/idle/devVerbs.lua
-- The dev command channel's config-changing verbs (camera, stance, roam).
--
-- PURE: each verb takes the live config table and the text after the verb, mutates the
-- config, and returns a one-line message for the log -- or nil plus a usage string.
-- They live here, not in idleDirector.lua, so that file does not keep growing; it only
-- dispatches (see applyDevCommand). Parsing of the verb itself is uiReport.parseCommand.

local cameraMod = require('scripts.idle.camera')
local stance = require('scripts.idle.stance')

local M = {}

local function describeCamera(cam)
  return ('camera isometric=%s mode=%s pitch=%s yaw=%s distance=%s'):format(
    tostring(cam.isometric), tostring(cam.mode), tostring(cam.pitch), tostring(cam.yaw), tostring(cam.distance))
end

--- camera on | off | iso | pitch <rad> | yaw <rad|free> | distance <units>
function M.camera(cfg, text)
  cfg.camera = cfg.camera or {}
  local cam = cfg.camera
  local op, rest = (text or ''):match('^(%S+)%s*(.*)$')
  op = (op or ''):lower()
  if op == 'on' then
    cam.isometric = true
  elseif op == 'off' then
    cam.isometric = false
  elseif op == 'iso' then
    cameraMod.applyPreset(cam)
  elseif op == 'pitch' then
    cam.pitch = tonumber(rest) or cam.pitch
  elseif op == 'yaw' then
    if rest == 'free' then cam.yaw = nil else cam.yaw = tonumber(rest) or cam.yaw end
  elseif op == 'distance' then
    cam.distance = tonumber(rest) or cam.distance
  elseif op == 'static' or op == 'third' then
    cam.mode = op
  elseif op == 'smoothing' then
    cam.smoothing = tonumber(rest) or cam.smoothing
  else
    return nil, 'camera needs on|off|iso|static|third|smoothing <0..1>|pitch <radians>|yaw <radians|free>|distance <units>'
  end
  return describeCamera(cam)
end

--- stance cautious | normal | bold
function M.stance(cfg, text)
  local name = ((text or ''):match('^(%S+)') or ''):lower()
  local ok, err = stance.apply(cfg, name)
  if not ok then return nil, err end
  local t, g = cfg.thresholds, cfg.guardian
  return ('stance %s: flee at %.0f%% health / danger %.2f, engage below %.2f, retreat at %.0f%%'):format(
    name, t.fleeHealthFraction * 100, t.dangerFlee, t.dangerEngage, g.retreatHealthFraction * 100)
end

--- roam on | off
function M.roam(cfg, text)
  local op = ((text or ''):match('^(%S+)') or ''):lower()
  if op ~= 'on' and op ~= 'off' then return nil, 'roam needs on|off' end
  cfg.behaviour = cfg.behaviour or {}
  cfg.behaviour.roam = (op == 'on')
  return 'roam ' .. op
end

return M
