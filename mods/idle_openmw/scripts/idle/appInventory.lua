-- scripts/idle/appInventory.lua
-- The inventory as the native Android app sees it, and the three things it may do with it.
--
-- WHY A MODULE OF ITS OWN
-- appPayload.lua is the whole mod<->app contract, but the inventory has enough rules (what is worth
-- sending, how it is ordered, which commands are legal) that folding them in would make it the
-- monolith docs/hud-design.md warns against. appPayload calls into this file and nothing else.
--
-- THE PLAYER DIRECTS, THE CHARACTER WEARS
-- The app can ask for three verbs, all of them about OUTFIT, never about steering:
--   equip   { id }    put a carried item on (the slot comes from the item itself)
--   unequip { slot }  take what is in a slot off
--   unpin   { slot }  hand a slot back to the automatic gear picker (scripts/idle/gear.lua)
-- Equipping or unequipping by hand pins the slot (gear.observePins sees a change it did not ask
-- for), so the character keeps what the player chose. `pinned` in the payload says which slots.
--
-- Pure: no engine, no I/O.

local equipment = require('scripts.idle.equipment')

local M = {}

--- A phone list that scrolls through 400 rows is not a decision screen; the rest stays in the game.
M.MAX_ITEMS = 60

--- Sort rank per kind: what the player is most likely to dress the character in comes first.
local KIND_RANK = { weapon = 1, armor = 2, clothing = 3, light = 4 }

local VERBS = { equip = true, unequip = true, unpin = true }

local SLOT_VALID = {}
for _, slot in ipairs(equipment.SLOT_ORDER) do SLOT_VALID[slot] = true end

local function whole(value)
  if type(value) ~= 'number' or value ~= value then return nil end
  return math.floor(value + 0.5)
end

local function oneDecimal(value)
  if type(value) ~= 'number' or value ~= value then return nil end
  return math.floor(value * 10 + 0.5) / 10
end

--- "ebony_dagger_01" -> "Ebony Dagger 01": the record id is all some items have for a name.
function M.titleFromId(id)
  local text = tostring(id or ''):gsub('[_%-]+', ' ')
  text = text:gsub('(%a)([%w\']*)', function(first, rest) return first:upper() .. rest end)
  return text
end

local function rowFor(item, pinned)
  local slot = item.equipSlot
  local stat, statLabel
  if item.kind == 'weapon' and type(item.damage) == 'number' and item.damage > 0 then
    stat, statLabel = whole(item.damage), 'damage'
  elseif item.kind == 'armor' and type(item.armor) == 'number' and item.armor > 0 then
    stat, statLabel = whole(item.armor), 'armor'
  end
  return {
    id = tostring(item.id),
    name = (type(item.name) == 'string' and item.name ~= '') and item.name or M.titleFromId(item.id),
    count = whole(item.count) or 1,
    kind = item.kind or 'other',
    slot = slot,
    slotLabel = slot and equipment.slotLabel(slot) or nil,
    worn = item.equipped == true,
    pinned = slot ~= nil and pinned[slot] == true or nil,
    canWear = item.equippable == true and slot ~= nil or nil,
    stat = stat,
    statLabel = statLabel,
    weight = oneDecimal(item.weight),
    value = whole(item.value),
  }
end

--- Order: worn first, then wearable things by kind, then the rest by value. Ties break on id so the
--- list does not shuffle between pushes (a list that reorders itself is a list you cannot tap).
local function before(a, b)
  if a.worn ~= b.worn then return a.worn end
  local ra, rb = KIND_RANK[a.kind] or 9, KIND_RANK[b.kind] or 9
  if (a.canWear == true) ~= (b.canWear == true) then return a.canWear == true end
  if ra ~= rb then return ra < rb end
  if (a.value or 0) ~= (b.value or 0) then return (a.value or 0) > (b.value or 0) end
  return a.id < b.id
end

--- The panel's inventory -> what is sent. `pinnedSlots` is the list gear.serializePins makes.
--- @return table { items = {...}, pinned = {slot,...}, total = <number carried before the cap> }
function M.project(inventory, pinnedSlots)
  local pinned = {}
  for _, slot in ipairs(type(pinnedSlots) == 'table' and pinnedSlots or {}) do pinned[slot] = true end

  local rows = {}
  for _, item in ipairs(type(inventory) == 'table' and inventory or {}) do
    if type(item) == 'table' and item.id ~= nil then rows[#rows + 1] = rowFor(item, pinned) end
  end
  table.sort(rows, before)

  local total = #rows
  while #rows > M.MAX_ITEMS do rows[#rows] = nil end

  local list = {}
  for slot in pairs(pinned) do list[#list + 1] = slot end
  table.sort(list)
  return { items = rows, pinned = list, total = total }
end

--- Is this one of the outfit verbs?
function M.isVerb(id) return VERBS[id] == true end

--- Check a verb's payload. Returns the payload to act on, or nil and why not.
function M.checkPayload(id, payload)
  if not VERBS[id] then return nil, 'not an outfit command: ' .. tostring(id) end
  if type(payload) ~= 'table' then return nil, id .. ' needs a payload' end
  if id == 'equip' then
    if type(payload.id) ~= 'string' or payload.id == '' then return nil, 'equip needs an item id' end
    return { id = payload.id }
  end
  if type(payload.slot) ~= 'string' or not SLOT_VALID[payload.slot] then
    return nil, id .. ' needs a known slot, got ' .. tostring(payload.slot)
  end
  return { slot = payload.slot }
end

return M
