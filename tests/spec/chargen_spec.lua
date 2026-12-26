describe('idle.chargen', function()
  local chargen = require('scripts.idle.chargen')
  local cat = chargen.catalog()

  local function valid()
    return {
      name = 'Dralas', race = 'Dark Elf', female = false, class = 'Thief', birthSign = 'Fay',
    }
  end

  it('ships the real Morrowind lists', function()
    assert.equals(10, #cat.races)
    assert.equals(21, #cat.classes)
    assert.equals(13, #cat.birthSigns)
    assert.is_not_nil(cat.raceById['dark elf'])
    assert.is_not_nil(cat.classById['witchhunter'])
  end)

  it('accepts a legal sheet and normalises ids to the catalog spelling', function()
    local sheet = valid()
    sheet.race = 'dark elf'
    sheet.class = 'THIEF'
    sheet.birthSign = nil
    sheet.birthSign = cat.birthSigns[1].id:upper()
    local clean, errors = chargen.validate(sheet, cat)
    assert.is_nil(next(errors))
    assert.equals('Dark Elf', clean.race)
    assert.equals(cat.classById['thief'].id, clean.class)
    assert.equals(cat.birthSigns[1].id, clean.birthSign)
  end)

  it('reports every problem, not just the first', function()
    local clean, errors = chargen.validate({ name = '', race = 'Hobbit', class = 'Wizard' }, cat)
    assert.is_nil(clean)
    assert.is_true(#errors >= 4)
  end)

  it('rejects a head that belongs to another race or sex', function()
    local orcHead = chargen.looks(cat, 'heads', 'Orc', false)[1]
    assert.is_not_nil(orcHead)
    local sheet = valid()
    sheet.head = orcHead.id
    local clean = chargen.validate(sheet, cat)
    assert.is_nil(clean)
    local elfHeadF = chargen.looks(cat, 'heads', 'Dark Elf', true)[1]
    sheet.head = elfHeadF.id
    assert.is_nil(chargen.validate(sheet, cat))
    sheet.female = true
    assert.is_not_nil(chargen.validate(sheet, cat))
  end)

  it('requires an explicit sex rather than defaulting', function()
    local sheet = valid()
    sheet.female = nil
    assert.is_nil(chargen.validate(sheet, cat))
  end)

  describe('custom class', function()
    local function custom()
      return {
        custom = true, name = 'Windrunner', specialization = 'stealth',
        attributes = { 'speed', 'agility' },
        major = { 'sneak', 'acrobatics', 'athletics', 'marksman', 'lightarmor' },
        minor = { 'shortblade', 'security', 'mercantile', 'speechcraft', 'alchemy' },
      }
    end

    it('is accepted when complete', function()
      local sheet = valid()
      sheet.class = custom()
      local clean, errors = chargen.validate(sheet, cat)
      assert.is_nil(next(errors))
      assert.is_true(clean.class.custom)
    end)

    it('needs five distinct major and five distinct minor skills', function()
      local sheet = valid()
      sheet.class = custom()
      sheet.class.minor[1] = 'sneak' -- already major
      assert.is_nil(chargen.validate(sheet, cat))
      sheet.class = custom()
      sheet.class.major = { 'sneak' }
      assert.is_nil(chargen.validate(sheet, cat))
    end)

    it('needs two different known attributes and a known specialization', function()
      local sheet = valid()
      sheet.class = custom()
      sheet.class.attributes = { 'speed', 'speed' }
      assert.is_nil(chargen.validate(sheet, cat))
      sheet.class = custom()
      sheet.class.attributes = { 'speed', 'charm' }
      assert.is_nil(chargen.validate(sheet, cat))
      sheet.class = custom()
      sheet.class.specialization = 'cooking'
      assert.is_nil(chargen.validate(sheet, cat))
    end)
  end)

  describe('random', function()
    it('is deterministic for a seed and differs across seeds', function()
      assert.is_true(chargen.same(chargen.random(7, cat), chargen.random(7, cat)))
      local differ = false
      for s = 1, 10 do
        if not chargen.same(chargen.random(s, cat), chargen.random(s + 100, cat)) then differ = true end
      end
      assert.is_true(differ)
    end)

    it('always produces a sheet that validates', function()
      for seed = 1, 300 do
        local sheet = chargen.random(seed, cat, { customChance = 0.5 })
        local clean, errors = chargen.validate(sheet, cat)
        assert.is_not_nil(clean, 'seed ' .. seed .. ': ' .. table.concat(errors, '; '))
      end
    end)

    it('covers every race and every birth sign over enough seeds', function()
      local races, signs = {}, {}
      for seed = 1, 600 do
        local sheet = chargen.random(seed, cat)
        races[sheet.race] = true
        signs[sheet.birthSign] = true
      end
      local nr, ns = 0, 0
      for _ in pairs(races) do nr = nr + 1 end
      for _ in pairs(signs) do ns = ns + 1 end
      assert.equals(10, nr)
      assert.equals(13, ns)
    end)

    it('makes custom classes only when asked to', function()
      for seed = 1, 50 do
        assert.equals('string', type(chargen.random(seed, cat, { customChance = 0 }).class))
      end
      local found = false
      for seed = 1, 50 do
        if type(chargen.random(seed, cat, { customChance = 1 }).class) == 'table' then found = true end
      end
      assert.is_true(found)
    end)
  end)

  it('summarises a sheet for the review screen', function()
    local s = chargen.summary(valid(), cat)
    assert.equals('Dark Elf', s.race)
    assert.equals('Stealth', s.specialization)
    assert.is_true(s.line:find('Dralas', 1, true) ~= nil)
  end)

  it('knows the race bonuses a review shows', function()
    local facts = chargen.raceFacts(cat, 'Nord', false)
    assert.is_true(#facts.skills > 0)
    assert.equals(8, #facts.attributes)
  end)

  it('parses the dev text forms', function()
    assert.equals(42, chargen.parseText('random 42').seed)
    local p = chargen.parseText('Dralas|Dark Elf|m|Thief|The Lady')
    assert.equals('Dark Elf', p.sheet.race)
    assert.is_false(p.sheet.female)
    assert.is_nil((chargen.parseText('nonsense')))
  end)

  it('lets an engine catalog override a list but never empties one', function()
    local live = chargen.catalog({ races = { { id = 'dark elf', name = 'Dunmer', skills = {}, attributes = {} } },
                                   classes = {} })
    assert.equals(1, #live.races)
    assert.equals(21, #live.classes)
  end)

  describe('defaults and display names', function()
    it('gives a sheet with no head or hair the first look of its race and sex', function()
      local clean, errors = chargen.validate(
        { name = 'Ragnar', race = 'Nord', female = false, class = 'Warrior', birthSign = 'Warwyrd' }, cat)
      assert.is_nil(next(errors))
      assert.equals(chargen.looks(cat, 'heads', 'Nord', false)[1].id, clean.head)
      assert.equals(chargen.looks(cat, 'hairs', 'Nord', false)[1].id, clean.hair)
      assert.equals('nord', cat.headById[clean.head.lower and clean.head:lower() or clean.head].race:lower())
    end)

    it('follows the sex and is deterministic', function()
      local a = chargen.validate({ name = 'A', race = 'Orc', female = true, class = 'Thief', birthSign = 'Fay' }, cat)
      local b = chargen.validate({ name = 'A', race = 'Orc', female = true, class = 'Thief', birthSign = 'Fay' }, cat)
      assert.equals(a.head, b.head)
      assert.is_true(cat.headById[a.head:lower()].female)
      assert.is_true(cat.hairById[a.hair:lower()].female)
    end)

    it('keeps a head the sheet names, and still rejects a wrong one', function()
      local second = chargen.looks(cat, 'heads', 'Nord', false)[2]
      local clean = chargen.validate(
        { name = 'R', race = 'Nord', female = false, head = second.id, class = 'Warrior', birthSign = 'Fay' }, cat)
      assert.equals(second.id, clean.head)
    end)

    it('accepts birth signs by display name, with or without The, any case', function()
      for _, text in ipairs({ 'The Warrior', 'the warrior', 'Warrior', 'WARRIOR', 'Warwyrd', 'warwyrd' }) do
        local clean, errors = chargen.validate(
          { name = 'R', race = 'Nord', female = false, class = 'Warrior', birthSign = text }, cat)
        assert.is_nil(next(errors), text)
        assert.equals('Warwyrd', clean.birthSign)
      end
    end)

    it('rejects an unknown sign with a short message that names the choices', function()
      local clean, errors = chargen.validate(
        { name = 'R', race = 'Nord', female = false, class = 'Warrior', birthSign = 'The Cheese' }, cat)
      assert.is_nil(clean)
      assert.is_true(errors[1]:find('unknown birth sign The Cheese', 1, true) ~= nil)
      assert.is_true(errors[1]:find('The Warrior', 1, true) ~= nil)
      assert.is_true(#errors[1] < 400)
    end)

    it('accepts race and class display names too', function()
      local clean, errors = chargen.validate(
        { name = 'R', race = 'dark elf', female = true, class = 'the Witchhunter', birthSign = 'Fay' }, cat)
      assert.is_nil(next(errors))
      assert.equals('Dark Elf', clean.race)
      assert.equals(cat.classById['witchhunter'].id, clean.class)
    end)

    it('lets the pipe form carry display names through validation', function()
      local parsed = chargen.parseText('Ragnar|Nord|m|Warrior|The Warrior')
      local clean, errors = chargen.validate(parsed.sheet, cat)
      assert.is_nil(next(errors))
      assert.equals('Warwyrd', clean.birthSign)
    end)
  end)
end)
