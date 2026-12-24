describe('idle.debugLayout', function()
  local layout = require('scripts.idle.debugLayout')

  local function within(rect, w, h)
    return rect.x >= 0 and rect.y >= 0 and rect.x + rect.width <= w and rect.y + rect.height <= h
  end

  it('keeps the field names other code reads', function()
    local L = layout.compute({ x = 1080, y = 2340 }, nil)
    assert.is_not_nil(L.scale)
    assert.is_not_nil(L.textScale)
    for _, key in ipairs({ 'x', 'y', 'width', 'height' }) do
      assert.is_not_nil(L.narration[key])
      assert.is_not_nil(L.card[key])
    end
  end)

  it('puts the card in the top-left, wider on portrait than landscape', function()
    local portrait = layout.compute({ x = 1080, y = 2340 }, nil)
    local landscape = layout.compute({ x = 1600, y = 900 }, nil)
    assert.is_true(portrait.card.x < 1080 / 4 and portrait.card.y < 2340 / 4)
    assert.is_true(portrait.card.width / 1080 > landscape.card.width / 1600)
  end)

  it('never makes the card taller than 22% of the screen', function()
    for _, size in ipairs({ { 1080, 2340 }, { 1600, 900 }, { 720, 1280 }, { 2400, 1080 } }) do
      local L = layout.compute({ x = size[1], y = size[2] }, { ui = { textScale = 3 } })
      assert.is_true(L.card.height <= size[2] * 0.22 + 1)
      assert.is_true(within(L.card, size[1], size[2]))
    end
  end)

  it('centres the narration along the bottom, clear of the card', function()
    for _, size in ipairs({ { 1080, 2340 }, { 1600, 900 }, { 720, 1280 } }) do
      local L = layout.compute({ x = size[1], y = size[2] }, nil)
      local r = L.narration
      assert.is_true(within(r, size[1], size[2]))
      assert.is_true(math.abs(r.x - (size[1] - (r.x + r.width))) <= 2)
      assert.is_true(r.y >= L.card.y + L.card.height)
    end
  end)

  it('is wide enough for a sentence on a small screen', function()
    assert.is_true(layout.compute({ x = 720, y = 1280 }, nil).narration.width >= 300)
  end)

  it('copes with a missing screen', function()
    assert.is_not_nil(layout.compute(nil, nil).card)
  end)

  it('contains() tells card taps from world taps', function()
    local L = layout.compute({ x = 1080, y = 2340 }, nil)
    assert.is_true(layout.contains(L.card, L.card.x + 5, L.card.y + 5))
    assert.is_false(layout.contains(L.card, 1070, 2300))
    assert.is_false(layout.contains(L.card, nil, 3))
  end)
end)
