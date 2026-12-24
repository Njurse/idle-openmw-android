-- scripts/idle/progression.lua
-- Character growth the way Morrowind counts it, as a pure tracker + planner.
--
-- Morrowind levels you when TEN skill increases have landed in your class's
-- major/minor skills. When you then rest, you pick three attributes to raise, and
-- each pick is worth more the more skill increases fed that attribute this level
-- (x1 for none up to x5 for ten or more). OpenMW's Lua API does not expose those
-- counters (docs/limitations.md 1.3), so this module rebuilds them by diffing the
-- skill bases it sees from one snapshot to the next. That also credits gains from
-- ordinary use (swinging a sword), not only the simulated training.
--
-- Pure: no engine, no I/O. State is a plain table so it can be saved.

local M = {}

M.INCREASES_PER_LEVEL = 10
M.ATTRIBUTE_CAP = 100
M.PICKS = 3

--- The attribute each skill is governed by (Morrowind, vanilla).
M.SKILL_ATTRIBUTE = {
  block = 'agility', armorer = 'endurance', mediumarmor = 'endurance',
  heavyarmor = 'endurance', bluntweapon = 'strength', longblade = 'strength',
  axe = 'strength', spear = 'endurance', athletics = 'speed',
  enchant = 'intelligence', destruction = 'willpower', alteration = 'willpower',
  illusion = 'personality', conjuration = 'intelligence', mysticism = 'willpower',
  restoration = 'willpower', alchemy = 'intelligence', unarmored = 'speed',
  security = 'intelligence', sneak = 'agility', acrobatics = 'strength',
  lightarmor = 'agility', shortblade = 'speed', marksman = 'agility',
  mercantile = 'personality', speechcraft = 'personality', handtohand = 'strength',
}

--- Attribute gain per pick, by how many skill increases fed that attribute.
function M.multiplier(increases, attribute)
  if attribute == 'luck' then return 1 end   -- luck never scales
  if increases >= 10 then return 5 end
  if increases >= 8 then return 4 end
  if increases >= 5 then return 3 end
  if increases >= 1 then return 2 end
  return 1
end

--- A stat's BASE value (what training and level-ups change), from a number or a table.
local function readBase(entry)
  if type(entry) == 'number' then return entry end
  if type(entry) == 'table' then return entry.base or entry.modified or entry.current or 0 end
  return 0
end

local function skillSet(list)
  local set = {}
  for _, id in ipairs(list or {}) do set[id] = true end
  return set
end

--- A fresh tracker. `baseline` fields are filled on the first observe().
function M.new()
  return { level = nil, bases = nil, counted = 0, perAttribute = {} }
end

--- Feed one snapshot's player view. Returns the number of NEW counted increases.
--- Counts toward the level only for class major/minor skills (all skills, if the
--- class lists none); every increase counts toward its attribute's multiplier.
function M.observe(tracker, player, classDef)
  player = player or {}
  local counting = skillSet(classDef and classDef.majorSkills)
  for id in pairs(skillSet(classDef and classDef.minorSkills)) do counting[id] = true end
  local countAll = next(counting) == nil

  local level = player.level or 1
  local bases, fresh = {}, 0
  for id, entry in pairs(player.skills or {}) do bases[id] = readBase(entry) end

  -- a level-up (ours or the game's) closes the books on this level
  if tracker.level and level > tracker.level then
    tracker.counted = 0
    tracker.perAttribute = {}
  end
  tracker.level = level

  if tracker.bases then
    for id, value in pairs(bases) do
      local before = tracker.bases[id]
      if before and value > before then
        local gained = value - before
        local attribute = M.SKILL_ATTRIBUTE[id]
        if attribute then
          tracker.perAttribute[attribute] = (tracker.perAttribute[attribute] or 0) + gained
        end
        if countAll or counting[id] then
          tracker.counted = tracker.counted + gained
          fresh = fresh + gained
        end
      end
    end
  end
  tracker.bases = bases
  return fresh
end

function M.isReady(tracker, perLevel)
  return (tracker.counted or 0) >= (perLevel or M.INCREASES_PER_LEVEL)
end

--- Choose up to three attributes to raise. Biggest multiplier first (that is the
--- whole point of waiting for a good level), then the class's favoured attributes,
--- then the lowest current value. Returns { { attribute=, gain=, from=, to= }, ... }.
function M.planLevelUp(tracker, attributes, classDef)
  local favoured = skillSet(classDef and classDef.favoredAttributes)
  local rows = {}
  for id, entry in pairs(attributes or {}) do
    local base = readBase(entry)
    if base < M.ATTRIBUTE_CAP then
      local mult = M.multiplier((tracker.perAttribute or {})[id] or 0, id)
      rows[#rows + 1] = { attribute = id, base = base, mult = mult, favoured = favoured[id] and 1 or 0 }
    end
  end
  table.sort(rows, function(a, b)
    if a.mult ~= b.mult then return a.mult > b.mult end
    if a.favoured ~= b.favoured then return a.favoured > b.favoured end
    if a.base ~= b.base then return a.base < b.base end
    return a.attribute < b.attribute
  end)
  local plan = {}
  for i = 1, math.min(M.PICKS, #rows) do
    local row = rows[i]
    local to = math.min(M.ATTRIBUTE_CAP, row.base + row.mult)
    plan[i] = { attribute = row.attribute, gain = to - row.base, from = row.base, to = to }
  end
  return plan
end

--- Roll skill progress forward: `gain` is a fraction of one skill point.
--- Returns the new { base, progress } and whether a whole point was earned.
function M.advanceSkill(base, progress, gain, cap)
  cap = cap or 100
  local total = (progress or 0) + (gain or 0)
  local newBase = base
  local earned = false
  while total >= 1 and newBase < cap do
    total = total - 1
    newBase = newBase + 1
    earned = true
  end
  if newBase >= cap then total = 0 end
  return newBase, total, earned
end

function M.serialize(tracker)
  return { level = tracker.level, counted = tracker.counted, perAttribute = tracker.perAttribute }
end

--- Restore saved counters. Bases are NOT saved: the next observe() re-baselines,
--- so a gain made while the game was closed is simply not counted twice.
function M.load(tracker, data)
  if type(data) ~= 'table' then return tracker end
  tracker.level = data.level
  tracker.counted = data.counted or 0
  tracker.perAttribute = data.perAttribute or {}
  tracker.bases = nil
  return tracker
end

return M
