-- tests/spec/appInventory_spec.lua
-- What the Android inventory screen is sent, and which outfit commands it may send back.

describe('idle.appInventory', function()
  local appInventory = require('scripts.idle.appInventory')
  local appPayload = require('scripts.idle.appPayload')
  local json = require('scripts.idle.json')

  --- No deep-equal in the harness: compare the encoded form (the encoder sorts its keys).
  local function same(expected, actual) assert.equals(json.encode(expected), json.encode(actual)) end

  local function item(id, extra)
    local row = { id = id, count = 1, value = 10, weight = 1, kind = 'misc', equipped = false }
    for key, value in pairs(extra or {}) do row[key] = value end
    return row
  end

  local PACK = {
    item('bread', { value = 1 }),
    item('iron_dagger', { kind = 'weapon', typeName = 'ShortBladeOneHand', equipSlot = 'CarriedRight',
      equippable = true, damage = 8.4, name = 'Iron Dagger', value = 20 }),
    item('chitin_cuirass', { kind = 'armor', equipSlot = 'Cuirass', equippable = true, armor = 18,
      equipped = true, value = 120 }),
    item('lockpick', { kind = 'lockpick', value = 5 }),
    item('ring_of_luck', { kind = 'clothing', equipSlot = 'LeftRing', equippable = true, value = 90 }),
  }

  describe('project', function()
    it('lists what is worn first, then wearable things, then the rest', function()
      local out = appInventory.project(PACK, {})
      local ids = {}
      for _, row in ipairs(out.items) do ids[#ids + 1] = row.id end
      same({ 'chitin_cuirass', 'iron_dagger', 'ring_of_luck', 'lockpick', 'bread' }, ids)
    end)

    it('names an item from its record, or from its id when the record has no name', function()
      local out = appInventory.project(PACK, {})
      local byId = {}
      for _, row in ipairs(out.items) do byId[row.id] = row end
      assert.equals('Iron Dagger', byId.iron_dagger.name)
      assert.equals('Chitin Cuirass', byId.chitin_cuirass.name)
    end)

    it('carries the stat the picker compares, rounded, with what it measures', function()
      local out = appInventory.project(PACK, {})
      local byId = {}
      for _, row in ipairs(out.items) do byId[row.id] = row end
      assert.equals(8, byId.iron_dagger.stat)
      assert.equals('damage', byId.iron_dagger.statLabel)
      assert.equals(18, byId.chitin_cuirass.stat)
      assert.equals('armor', byId.chitin_cuirass.statLabel)
      assert.is_nil(byId.bread.stat)
    end)

    it('marks the slots the player pinned, on the item and in the list', function()
      local out = appInventory.project(PACK, { 'Cuirass' })
      same({ 'Cuirass' }, out.pinned)
      assert.is_true(out.items[1].pinned)
      assert.is_nil(out.items[2].pinned)
    end)

    it('says which slot an item goes in, in words', function()
      local out = appInventory.project(PACK, {})
      local byId = {}
      for _, row in ipairs(out.items) do byId[row.id] = row end
      assert.equals('Right hand', byId.iron_dagger.slotLabel)
      assert.is_true(byId.iron_dagger.canWear)
      assert.is_nil(byId.bread.canWear)
    end)

    it('caps the list but still reports how much is carried', function()
      local many = {}
      for i = 1, appInventory.MAX_ITEMS + 25 do many[i] = item(string.format('junk_%03d', i)) end
      local out = appInventory.project(many, {})
      assert.equals(appInventory.MAX_ITEMS, #out.items)
      assert.equals(appInventory.MAX_ITEMS + 25, out.total)
    end)

    it('keeps worn gear even when the pack is over the cap', function()
      local many = {}
      for i = 1, appInventory.MAX_ITEMS + 5 do many[i] = item(string.format('a_%03d', i), { value = 999 }) end
      many[#many + 1] = item('zz_helm', { kind = 'armor', equipSlot = 'Helmet', equippable = true, equipped = true })
      assert.equals('zz_helm', appInventory.project(many, {}).items[1].id)
    end)

    it('is stable between calls, so the list does not shuffle under a finger', function()
      local a, b = appInventory.project(PACK, {}), appInventory.project(PACK, {})
      same(a, b)
    end)

    it('survives a missing inventory and junk rows', function()
      same({}, appInventory.project(nil, nil).items)
      assert.equals(0, #appInventory.project({ 'x', {}, false }, {}).items)
    end)
  end)

  describe('checkPayload', function()
    it('wants an item id to equip', function()
      same({ id = 'iron_dagger' }, appInventory.checkPayload('equip', { id = 'iron_dagger' }))
      local ok, why = appInventory.checkPayload('equip', {})
      assert.is_nil(ok)
      assert.is_true(why:find('item id') ~= nil)
    end)

    it('wants a real slot to unequip or unpin, and refuses an invented one', function()
      same({ slot = 'Helmet' }, appInventory.checkPayload('unequip', { slot = 'Helmet' }))
      same({ slot = 'Cuirass' }, appInventory.checkPayload('unpin', { slot = 'Cuirass' }))
      local ok, why = appInventory.checkPayload('unequip', { slot = 'Tail' })
      assert.is_nil(ok)
      assert.is_true(why:find('Tail') ~= nil)
    end)

    it('refuses a missing payload', function()
      assert.is_nil((appInventory.checkPayload('unpin', nil)))
    end)
  end)

  describe('through the app contract', function()
    it('is part of every payload', function()
      local payload = appPayload.project({ inventory = PACK, pinnedSlots = { 'Cuirass' } })
      assert.equals(5, #payload.inventory.items)
      same({ 'Cuirass' }, payload.inventory.pinned)
    end)

    it('round-trips through the json encoder the app decodes', function()
      local json = require('scripts.idle.json')
      local decoded = json.decode(json.encode(appPayload.project({ inventory = PACK })))
      assert.equals('chitin_cuirass', decoded.inventory.items[1].id)
      assert.is_true(decoded.inventory.items[1].worn)
    end)

    it('turns the three outfit buttons into actions with a checked payload', function()
      local equip = appPayload.command('{"command":"equip","payload":{"id":"iron_dagger"}}')
      assert.equals('equip', equip.action)
      assert.equals('iron_dagger', equip.payload.id)
      local off = appPayload.command('{"command":"unequip","payload":{"slot":"Helmet"}}')
      assert.equals('unequip', off.action)
      local back = appPayload.command('{"command":"unpin","payload":{"slot":"Helmet"}}')
      assert.equals('unpin', back.action)
    end)

    it('refuses an outfit command with a bad payload instead of passing it on', function()
      local entry, why = appPayload.command('{"command":"unequip","payload":{"slot":"Tail"}}')
      assert.is_nil(entry)
      assert.is_true(why:find('slot') ~= nil)
      assert.is_nil((appPayload.command('{"command":"equip"}')))
    end)
  end)
end)
