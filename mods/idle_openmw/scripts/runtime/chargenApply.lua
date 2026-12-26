-- scripts/runtime/chargenApply.lua
-- ENGINE ADAPTER for character generation: turns a validated sheet (scripts/idle/chargen.lua)
-- into the fork's `types.Player.setCharacter` call and reads the result back.
--
-- It takes an INJECTED env { types, world, player } so the headless suite can drive it with fakes
-- (tests/spec/chargen_apply_spec.lua). It must run in a GLOBAL script: setCharacter, finishCharGen
-- and world.createRecord are all global-only (tools/dev/engine-build/patches/0005-...).
--
-- The engine call is the fork's; on a stock engine `types.Player.setCharacter` is nil and this
-- reports that plainly instead of pretending: Lua alone cannot set race, class or name.

local chargen = require('scripts.idle.chargen')

local M = {}

local function safe(fn, ...)
  local ok, value = pcall(fn, ...)
  if ok then return value end
  return nil, tostring(value)
end

--- Read back what the engine now holds for the player, as plain strings/booleans.
function M.readBack(env)
  local types, player = env.types, env.player
  local out = {}
  local Npc = types and types.NPC
  if Npc and type(Npc.record) == 'function' then
    local rec = safe(Npc.record, player)
    if rec then
      out.name = rec.name
      out.race = rec.race
      out.class = rec.class
      -- 0.52 exposes isMale on the NPC record (apps/openmw/mwlua/types/npc.cpp)
      if rec.isMale ~= nil then out.female = (rec.isMale == false) end
      out.head, out.hair = rec.head, rec.hair
    end
  end
  local Player = types and types.Player
  if Player and type(Player.getBirthSign) == 'function' then
    out.birthSign = safe(Player.getBirthSign, player)
  end
  return out
end

local function lower(s) return tostring(s or ''):lower() end

--- Compare a readback with what was asked; returns a list of mismatches (empty = verified).
function M.diff(sheet, got)
  local bad = {}
  local function check(label, want, have)
    if want ~= nil and lower(want) ~= lower(have) then
      bad[#bad + 1] = ('%s: asked %s, engine has %s'):format(label, tostring(want), tostring(have))
    end
  end
  check('name', sheet.name, got.name)
  check('race', sheet.race, got.race)
  if got.female ~= nil and sheet.female ~= nil and got.female ~= sheet.female then
    bad[#bad + 1] = ('sex: asked %s, engine has %s'):format(sheet.female and 'female' or 'male',
      got.female and 'female' or 'male')
  end
  check('birth sign', sheet.birthSign, got.birthSign)
  return bad
end

--- Apply a sheet.
--- @param env   { types, world, player, catalog? }
--- @param sheet table  as built by the app / chargen.random
--- @param opts  { finish: boolean } finish = also mark character generation done
--- @return table result { ok, errors, summary, applied, mismatches, finished }
function M.apply(env, sheet, opts)
  opts = opts or {}
  local cat = env.catalog or chargen.catalog()
  local clean, errors = chargen.validate(sheet, cat)
  if not clean then return { ok = false, errors = errors } end

  local Player = env.types and env.types.Player
  if not (Player and type(Player.setCharacter) == 'function') then
    return { ok = false, errors = { 'this engine has no types.Player.setCharacter (needs the fork, patch 0005)' } }
  end
  if not env.player then return { ok = false, errors = { 'no player object' } } end

  local call = {
    name = clean.name, race = clean.race, female = clean.female,
    head = clean.head, hair = clean.hair, birthSign = clean.birthSign,
  }

  if type(clean.class) == 'table' then
    -- a made-up class becomes a real class record first, then is chosen by id
    local Npc = env.types.NPC
    local classes = Npc and Npc.classes
    if not (classes and type(classes.createRecordDraft) == 'function'
        and env.world and type(env.world.createRecord) == 'function') then
      return { ok = false, errors = { 'this engine cannot create class records' } }
    end
    local draft, derr = safe(classes.createRecordDraft, {
      name = clean.class.name,
      description = clean.class.description,
      specialization = clean.class.specialization,
      attributes = clean.class.attributes,
      majorSkills = clean.class.major,
      minorSkills = clean.class.minor,
      isPlayable = true,
    })
    if not draft then return { ok = false, errors = { 'class draft failed: ' .. tostring(derr) } } end
    local record, cerr = safe(env.world.createRecord, draft)
    if not record then return { ok = false, errors = { 'class record failed: ' .. tostring(cerr) } } end
    call.class = record.id
  else
    call.class = clean.class
  end

  local _, err = safe(Player.setCharacter, env.player, call)
  if err then return { ok = false, errors = { 'setCharacter failed: ' .. err } } end

  local finished = false
  if opts.finish and type(Player.finishCharGen) == 'function' then
    local done = Player.isCharGenFinished and safe(Player.isCharGenFinished, env.player)
    if done ~= true then
      local _, ferr = safe(Player.finishCharGen, env.player)
      if ferr then return { ok = false, errors = { 'finishCharGen failed: ' .. ferr }, partial = true } end
      finished = true
    end
  end

  local got = M.readBack(env)
  local expected = { name = clean.name, race = clean.race, female = clean.female,
                     birthSign = clean.birthSign }
  return {
    ok = true,
    errors = {},
    summary = chargen.summary(clean, cat).line,
    applied = got,
    mismatches = M.diff(expected, got),
    finished = finished,
    classId = call.class,
  }
end

return M
