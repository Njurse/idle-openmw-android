-- scripts/idle/stance.lua
-- Risk stance: how willing the character is to stay in a fight.
--
-- PURE. A stance is just a named bundle of the thresholds that already exist in
-- config (thresholds.* read by goalScoring/combat, guardian.retreatHealthFraction
-- read by guardian). Nothing here decides *when* to flee; it only moves the
-- numbers those modules already use, so the behaviour stays in one place each.
--
-- 'normal' equals the shipped defaults in config.lua, so choosing it is a no-op.

local M = {}

M.NAMES = { 'cautious', 'normal', 'bold' }
M.DEFAULT = 'normal'

--: Per stance: health fraction at which fleeing is preferred, danger level at
--: which fleeing is preferred / below which fighting is fine, and the health
--: fraction at which the guardian withdraws the character from a fight.
M.PRESETS = {
  cautious = { fleeHealth = 0.50, dangerFlee = 0.45, dangerEngage = 0.15, retreatHealth = 0.60 },
  normal   = { fleeHealth = 0.20, dangerFlee = 0.70, dangerEngage = 0.35, retreatHealth = 0.35 },
  bold     = { fleeHealth = 0.10, dangerFlee = 0.90, dangerEngage = 0.55, retreatHealth = 0.20 },
}

--- Is `name` a known stance?
function M.isValid(name)
  return type(name) == 'string' and M.PRESETS[name] ~= nil
end

--- Write a stance's numbers into `cfg` (mutates it) and record the name.
--- @return boolean ok, string? err
function M.apply(cfg, name)
  if type(cfg) ~= 'table' then return false, 'no config' end
  name = type(name) == 'string' and name:lower() or name
  if not M.isValid(name) then
    return false, 'stance must be one of: ' .. table.concat(M.NAMES, ', ')
  end
  local p = M.PRESETS[name]
  cfg.thresholds = cfg.thresholds or {}
  cfg.guardian = cfg.guardian or {}
  cfg.behaviour = cfg.behaviour or {}
  cfg.thresholds.fleeHealthFraction = p.fleeHealth
  cfg.thresholds.dangerFlee = p.dangerFlee
  cfg.thresholds.dangerEngage = p.dangerEngage
  cfg.guardian.retreatHealthFraction = p.retreatHealth
  cfg.behaviour.stance = name
  return true
end

--- The stance currently recorded in `cfg` (defaults to 'normal').
function M.current(cfg)
  local name = cfg and cfg.behaviour and cfg.behaviour.stance
  if M.isValid(name) then return name end
  return M.DEFAULT
end

return M
