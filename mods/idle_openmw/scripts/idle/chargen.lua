-- scripts/idle/chargen.lua
-- PURE model of a Morrowind character: the "character sheet" a player picks in the app, the
-- catalog of legal choices, validation, a deterministic random generator, and a readable summary.
--
-- WHY THIS EXISTS
-- ---------------
-- Character creation in the engine is a chain of native dialogs Lua cannot press (docs/chargen.md).
-- The fork adds `types.Player.setCharacter(player, sheet)` (tools/dev/engine-build/patches/
-- 0005-lua-set-character.patch) which does what those dialogs end in. THIS module is everything
-- that happens before that call and needs no engine: what can be chosen, whether a choice is
-- legal, and what a sensible random pick looks like. It never requires openmw.* (AGENTS.md).
--
-- THE SHEET
--   { name = 'Dralas', race = 'Dark Elf', female = false, head = 'b_n_dark elf_m_head_02',
--     hair = 'b_n_dark elf_m_hair_01', birthSign = 'The Lady' (a sign id), class = 'Thief' }
--   `class` is a premade class id, or a CUSTOM class table:
--   { custom = true, name = 'Windrunner', specialization = 'stealth',
--     attributes = { 'speed', 'agility' }, major = { 5 skill ids }, minor = { 5 skill ids } }
--
-- The catalog defaults to scripts/idle/chargenData.lua (generated from Morrowind.esm); the runtime
-- can pass live engine records instead via `M.catalog(override)`.

local rng = require('scripts.idle.rng')

local M = {}

M.NAME_MAX = 31 -- the engine's name field is a short string; the dialog allows well under this

-- Morrowind-flavoured names, per race and sex. Plain ASCII on purpose (AGENTS.md).
local NAMES = {
  ['dark elf'] = { m = { 'Dralas', 'Athyn', 'Tedril', 'Varvur', 'Sadri', 'Ondres', 'Fenas', 'Galsa' },
                   f = { 'Ilvi', 'Mirisa', 'Llevana', 'Brara', 'Vivyne', 'Selyn', 'Rilvase', 'Dreynis' } },
  ['high elf'] = { m = { 'Aldyn', 'Caranthir', 'Erendil', 'Nalion' }, f = { 'Elanwe', 'Galadwen', 'Mirielle', 'Tinuviel' } },
  ['wood elf'] = { m = { 'Faelan', 'Haldir', 'Talvion', 'Sylnor' }, f = { 'Elaith', 'Lirael', 'Nimriel', 'Vaeris' } },
  breton = { m = { 'Gaston', 'Perrin', 'Aldric', 'Bertrand' }, f = { 'Isolde', 'Mirelle', 'Corinne', 'Odette' } },
  imperial = { m = { 'Marcus', 'Tiberius', 'Lucan', 'Decimus' }, f = { 'Aurelia', 'Livia', 'Octavia', 'Valeria' } },
  nord = { m = { 'Ragnar', 'Bjorn', 'Torvald', 'Hrolf' }, f = { 'Astrid', 'Freydis', 'Sigrid', 'Hild' } },
  orc = { m = { 'Gro-Mash', 'Ugruk', 'Bolgrim', 'Shagrat' }, f = { 'Gra-Bagol', 'Urzoga', 'Murbul', 'Ushnar' } },
  redguard = { m = { 'Cassim', 'Hakar', 'Tahir', 'Zahid' }, f = { 'Amira', 'Dalia', 'Nadira', 'Soraya' } },
  khajiit = { m = { 'Ra-Jirr', 'Kharjo', 'Dro-Sha', 'Kimbar' }, f = { 'Ahnissi', 'Sahra', 'Tamira', 'Zazhi' } },
  argonian = { m = { 'Sees-Many-Paths', 'Hides-His-Tail', 'Keeps-The-Flame', 'Dar-Ma' },
               f = { 'Waits-In-Reeds', 'Sings-To-Mud', 'Jeelus-Ra', 'Veetsha' } },
}
local NAME_FALLBACK = { m = { 'Nerevan', 'Dagoth', 'Caius' }, f = { 'Ilvi', 'Vivyne', 'Hasphat' } }

local function lower(s) return type(s) == 'string' and s:lower() or '' end

-- ---------------------------------------------------------------------------
-- catalog
-- ---------------------------------------------------------------------------

local indexByName
local function indexBy(list)
  local byLower = {}
  for _, entry in ipairs(list or {}) do
    if entry.id then byLower[lower(entry.id)] = entry end
  end
  return byLower
end

--- Display names are accepted as well as ids ('The Warrior' for the sign 'Warwyrd'). Compared
--- case-insensitively and without a leading 'The ', so 'warrior' and 'the warrior' both match.
local function nameKey(s)
  s = lower(s):gsub('^%s+', ''):gsub('%s+$', '')
  return (s:gsub('^the%s+', ''))
end

indexByName = function(list)
  local byKey = {}
  for _, entry in ipairs(list or {}) do
    if entry.name then
      local key = nameKey(entry.name)
      if byKey[key] == nil then byKey[key] = entry end
    end
  end
  return byKey
end

--- Look a race/class/sign up by id first, then by display name.
local function find(byId, byName, value)
  if type(value) ~= 'string' then return nil end
  return byId[lower(value)] or byName[nameKey(value)]
end

--- Build a catalog. `source` has the shape of chargenData.lua (races, classes, birthSigns, heads,
--- hairs, skills, attributes); omitted, the generated table is used. Anything missing from an
--- override falls back to the generated data, so a partial engine read never empties a list.
function M.catalog(source)
  local data = require('scripts.idle.chargenData')
  source = source or {}
  local cat = {}
  for _, key in ipairs({ 'attributes', 'skills', 'specializations', 'races', 'classes', 'birthSigns',
                         'heads', 'hairs' }) do
    local list = source[key]
    cat[key] = (type(list) == 'table' and #list > 0) and list or data[key]
  end
  cat.raceById = indexBy(cat.races)
  cat.classById = indexBy(cat.classes)
  cat.signById = indexBy(cat.birthSigns)
  cat.headById = indexBy(cat.heads)
  cat.hairById = indexBy(cat.hairs)
  cat.raceByName = indexByName(cat.races)
  cat.classByName = indexByName(cat.classes)
  cat.signByName = indexByName(cat.birthSigns)
  local set = {}
  for _, s in ipairs(cat.skills) do set[s] = true end
  cat.skillSet = set
  local attr = {}
  for _, a in ipairs(cat.attributes) do attr[a] = true end
  cat.attributeSet = attr
  local spec = {}
  for _, s in ipairs(cat.specializations) do spec[s] = true end
  cat.specSet = spec
  return cat
end

--- Heads or hairs (`kind` = 'heads' | 'hairs') a given race and sex may wear, in catalog order.
function M.looks(cat, kind, raceId, female)
  local out = {}
  local want = lower(raceId)
  for _, entry in ipairs(cat[kind] or {}) do
    if lower(entry.race) == want and (entry.female == true) == (female == true) then
      out[#out + 1] = entry
    end
  end
  return out
end

-- ---------------------------------------------------------------------------
-- validation
-- ---------------------------------------------------------------------------

local function checkName(name, errors)
  if type(name) ~= 'string' then
    errors[#errors + 1] = 'name is required'
    return nil
  end
  local trimmed = name:gsub('^%s+', ''):gsub('%s+$', '')
  if trimmed == '' then
    errors[#errors + 1] = 'name is empty'
    return nil
  end
  if #trimmed > M.NAME_MAX then
    errors[#errors + 1] = ('name is longer than %d characters'):format(M.NAME_MAX)
    return nil
  end
  -- control characters would corrupt the log line and the wire protocol
  if trimmed:find('[%c]') then
    errors[#errors + 1] = 'name has control characters'
    return nil
  end
  return trimmed
end

--- Validate a custom class table. Returns the cleaned class or nil, plus appended errors.
function M.checkCustomClass(c, cat, errors)
  local before = #errors
  local function err(m) errors[#errors + 1] = 'custom class: ' .. m end
  if type(c) ~= 'table' then err('is not a table'); return nil end
  local name = checkName(c.name, {})
  if not name then err('needs a name') end
  if not cat.specSet[c.specialization or ''] then err('specialization must be combat, magic or stealth') end

  local attrs = {}
  if type(c.attributes) ~= 'table' or #c.attributes ~= 2 then
    err('needs exactly two favored attributes')
  else
    for _, a in ipairs(c.attributes) do
      if not cat.attributeSet[a] then err('unknown attribute ' .. tostring(a)) end
      attrs[#attrs + 1] = a
    end
    if c.attributes[1] == c.attributes[2] then err('the two attributes must differ') end
  end

  local seen = {}
  local function skills(list, label)
    local out = {}
    if type(list) ~= 'table' or #list ~= 5 then
      err(('needs exactly five %s skills'):format(label))
      return out
    end
    for _, s in ipairs(list) do
      if not cat.skillSet[s] then err('unknown skill ' .. tostring(s))
      elseif seen[s] then err('skill ' .. s .. ' is listed twice')
      else seen[s] = true end
      out[#out + 1] = s
    end
    return out
  end
  local major = skills(c.major, 'major')
  local minor = skills(c.minor, 'minor')

  if #errors > before then return nil end
  return {
    custom = true, name = name, specialization = c.specialization,
    attributes = attrs, major = major, minor = minor,
    description = type(c.description) == 'string' and c.description or '',
  }
end

--- Check a sheet against a catalog.
--- @return table|nil clean   the normalised sheet (canonical ids), nil when invalid
--- @return string[] errors   every problem found, not just the first
function M.validate(sheet, cat)
  cat = cat or M.catalog()
  local errors = {}
  if type(sheet) ~= 'table' then return nil, { 'the sheet is not a table' } end

  local clean = {}
  clean.name = checkName(sheet.name, errors)

  local race = find(cat.raceById, cat.raceByName, sheet.race)
  if race then clean.race = race.id else errors[#errors + 1] = 'unknown race ' .. tostring(sheet.race) end

  if type(sheet.female) ~= 'boolean' then
    errors[#errors + 1] = 'sex (female = true|false) is required'
  else
    clean.female = sheet.female
  end

  -- head and hair are optional, but "left out" must not mean "keep whatever the player model
  -- had": a bypassed new game starts as a dark elf, so a Nord kept a dark elf head. Left out, the
  -- first head/hair of the race and sex is chosen (catalog order, so deterministic). When given
  -- they must belong to the chosen race and sex, or the character renders bald or headless.
  for _, pair in ipairs({ { 'head', 'headById' }, { 'hair', 'hairById' } }) do
    local key, index = pair[1], pair[2]
    if sheet[key] ~= nil then
      local entry = cat[index][lower(sheet[key])]
      if not entry then
        errors[#errors + 1] = ('unknown %s %s'):format(key, tostring(sheet[key]))
      elseif race and lower(entry.race) ~= lower(race.id) then
        errors[#errors + 1] = ('%s %s is not a %s look'):format(key, entry.id, race.id)
      elseif clean.female ~= nil and entry.female ~= clean.female then
        errors[#errors + 1] = ('%s %s is for the other sex'):format(key, entry.id)
      else
        clean[key] = entry.id
      end
    elseif race and clean.female ~= nil then
      local list = M.looks(cat, key == 'head' and 'heads' or 'hairs', race.id, clean.female)
      if list[1] then clean[key] = list[1].id end
    end
  end

  if type(sheet.class) == 'table' then
    clean.class = M.checkCustomClass(sheet.class, cat, errors)
  else
    local class = find(cat.classById, cat.classByName, sheet.class)
    if class then clean.class = class.id else errors[#errors + 1] = 'unknown class ' .. tostring(sheet.class) end
  end

  local sign = find(cat.signById, cat.signByName, sheet.birthSign)
  if sign then
    clean.birthSign = sign.id
  else
    local names = {}
    for _, b in ipairs(cat.birthSigns) do names[#names + 1] = b.name or b.id end
    errors[#errors + 1] = ('unknown birth sign %s (try: %s)'):format(tostring(sheet.birthSign), table.concat(names, ', '))
  end

  if #errors > 0 then return nil, errors end
  return clean, {}
end

-- ---------------------------------------------------------------------------
-- random generator
-- ---------------------------------------------------------------------------

local function pick(r, list)
  if #list == 0 then return nil end
  return list[r:range(1, #list)]
end

--- A complete, VALID random sheet. Deterministic for a seed (scripts/idle/rng.lua).
--- opts.customChance (0..1, default 0.15): how often the class is a made-up one.
function M.random(seed, cat, opts)
  cat = cat or M.catalog()
  opts = opts or {}
  -- Park-Miller's first draws for small seeds are all near zero, so a bare seed 1..600 would pick
  -- the same race every time. Scatter the seed and discard a few draws first.
  local r = rng.new((tonumber(seed) or 1) * 2654435 + 12345)
  for _ = 1, 6 do r:nextUInt() end
  local race = pick(r, cat.races)
  local female = r:float01() < 0.5

  local pool = NAMES[lower(race.id)] or NAME_FALLBACK
  local name = pick(r, pool[female and 'f' or 'm'] or NAME_FALLBACK.m)

  local heads = M.looks(cat, 'heads', race.id, female)
  local hairs = M.looks(cat, 'hairs', race.id, female)
  local head = pick(r, heads)
  local hair = pick(r, hairs)

  local class
  if r:float01() < (opts.customChance or 0.15) then
    -- a plausible made-up class: one specialization, two attributes, ten distinct skills
    local skills = {}
    for _, s in ipairs(cat.skills) do skills[#skills + 1] = s end
    for i = #skills, 2, -1 do
      local j = r:range(1, i)
      skills[i], skills[j] = skills[j], skills[i]
    end
    local a1 = pick(r, cat.attributes)
    local a2 = a1
    while a2 == a1 do a2 = pick(r, cat.attributes) end
    local prefix = { 'Wandering', 'Hollow', 'Ashland', 'Salt', 'Silent', 'Bitter', 'Ember' }
    local noun = { 'Blade', 'Pilgrim', 'Scholar', 'Hunter', 'Warden', 'Drifter', 'Reaver' }
    class = {
      custom = true,
      name = pick(r, prefix) .. ' ' .. pick(r, noun),
      specialization = pick(r, cat.specializations),
      attributes = { a1, a2 },
      major = { skills[1], skills[2], skills[3], skills[4], skills[5] },
      minor = { skills[6], skills[7], skills[8], skills[9], skills[10] },
      description = 'A path of your own making.',
    }
  else
    class = pick(r, cat.classes).id
  end

  return {
    name = name,
    race = race.id,
    female = female,
    head = head and head.id or nil,
    hair = hair and hair.id or nil,
    class = class,
    birthSign = pick(r, cat.birthSigns).id,
  }
end

-- ---------------------------------------------------------------------------
-- reading it back
-- ---------------------------------------------------------------------------

local function titleCase(s)
  return (tostring(s):gsub('(%a)([%w_]*)', function(a, b) return a:upper() .. b end))
end

--- Human-readable one-liners for the review screen and the log: name, race, class, sign.
function M.summary(sheet, cat)
  cat = cat or M.catalog()
  local race = cat.raceById[lower(sheet.race)]
  local sign = cat.signById[lower(sheet.birthSign)]
  local classText, spec
  if type(sheet.class) == 'table' then
    classText = sheet.class.name .. ' (custom)'
    spec = sheet.class.specialization
  else
    local class = cat.classById[lower(sheet.class)]
    classText = class and class.name or tostring(sheet.class)
    spec = class and class.specialization
  end
  return {
    name = sheet.name,
    race = race and race.name or tostring(sheet.race),
    sex = sheet.female and 'Female' or 'Male',
    class = classText,
    specialization = spec and titleCase(spec) or '?',
    birthSign = sign and sign.name or tostring(sheet.birthSign),
    line = ('%s, %s %s %s, born under %s'):format(
      sheet.name or '?', sheet.female and 'female' or 'male',
      race and race.name or tostring(sheet.race), classText, sign and sign.name or tostring(sheet.birthSign)),
  }
end

--- The skill and attribute facts a review screen shows for a race: { skills = {{id,bonus}}, ... }.
function M.raceFacts(cat, raceId, female)
  local race = cat.raceById[lower(raceId)]
  if not race then return nil end
  local attrs = {}
  for _, a in ipairs(cat.attributes) do
    local pair = race.attributes and race.attributes[a]
    if pair then attrs[#attrs + 1] = { id = a, value = pair[female and 2 or 1] } end
  end
  return { skills = race.skills or {}, attributes = attrs, abilities = race.abilities or {} }
end

--- Two sheets name the same character? (ids compared case-insensitively; custom classes by name)
function M.same(a, b)
  if type(a) ~= 'table' or type(b) ~= 'table' then return false end
  local function classKey(c) return type(c) == 'table' and ('custom:' .. lower(c.name)) or lower(c) end
  return a.name == b.name and lower(a.race) == lower(b.race) and (a.female == true) == (b.female == true)
    and classKey(a.class) == classKey(b.class) and lower(a.birthSign) == lower(b.birthSign)
end

-- ---------------------------------------------------------------------------
-- dev text form: "random [seed]" | "name|race|m/f|class|sign"
-- ---------------------------------------------------------------------------

--- Parse the dev-command text. Returns { op = 'random', seed = n } or { op = 'sheet', sheet = t }.
function M.parseText(text)
  text = (text or ''):gsub('^%s+', ''):gsub('%s+$', '')
  local op, rest = text:match('^(%S+)%s*(.*)$')
  if op and op:lower() == 'random' then return { op = 'random', seed = tonumber(rest) or 1 } end
  local parts = {}
  for field in (text .. '|'):gmatch('([^|]*)|') do parts[#parts + 1] = field:gsub('^%s+', ''):gsub('%s+$', '') end
  if #parts < 5 then return nil, 'chargen needs "random [seed]" or "name|race|m|f|class|sign"' end
  local sex = parts[3]:lower()
  return { op = 'sheet', sheet = {
    name = parts[1], race = parts[2], female = (sex == 'f' or sex == 'female'),
    class = parts[4], birthSign = parts[5],
  } }
end

return M
