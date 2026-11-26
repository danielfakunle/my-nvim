local expect = MiniTest.expect
local helpers = require('tests.helpers')
local child = helpers.new_config_neovim()

before_each(function() child.setup() end)

teardown(function() child.stop() end)

describe('keymaps', function()
  it('maps the core keys', function()
    local expected = {
      { 'n', 'j', 'Down' },
      { 'x', 'k', 'Up' },
      { 'n', '<C-H>', 'Go to Left Window' },
      { 'n', '<C-Up>', 'Increase Window Height' },
      { 'n', '<M-j>', 'Move Down' },
      { 'i', '<M-k>', 'Move Up' },
      { 'v', '<M-j>', 'Move Down' },
      { 'n', '<S-H>', 'Prev Buffer' },
      { 'n', '<S-L>', 'Next Buffer' },
      { 'n', '<Esc>', 'Escape and Clear hlsearch' },
      { 'i', '<Esc>', 'Escape and Clear hlsearch' },
      { 'n', 'n', 'Next Search Result' },
      { 'o', 'N', 'Prev Search Result' },
      { 'i', ',', 'Undo Break-point' },
      { 'i', '.', 'Undo Break-point' },
      { 'i', ';', 'Undo Break-point' },
      { 'i', '<C-S>', 'Save File' },
      { 'n', '<C-S>', 'Save File' },
      { 'x', '<', 'Indent Left' },
      { 'n', 'gco', 'Add Comment Below' },
      { 'n', 'gcO', 'Add Comment Above' },
      { 'n', '<Space>K', 'Keywordprg' },
      { 'n', '<Space>ur', 'Redraw / Clear hlsearch / Diff Update' },
      { 'n', '<Space>fn', 'New File' },
      { 'n', '<Space>xl', 'Location List' },
      { 'n', '<Space>xq', 'Quickfix List' },
      { 'n', '<Space>cd', 'Line Diagnostics' },
      { 'n', '<Space>-', 'Split Window Below' },
      { 'n', '<Space>|', 'Split Window Right' },
      { 'n', '<Space>qq', 'Quit All' },
      { 'n', '<Space>bb', 'Switch to Other Buffer' },
      { 'n', '<Space>`', 'Switch to Other Buffer' },
      { 'n', '<Space>bD', 'Delete Buffer and Window' },
      { 'n', '<Space><Tab><Tab>', 'New Tab' },
      { 'n', '<Space><Tab>d', 'Close Tab' },
      { 'n', '<Space>ui', 'Inspect Pos' },
      { 'n', '<Space>uI', 'Inspect Tree' },
    }
    for _, m in ipairs(expected) do
      expect.equality({ m[1], m[2], helpers.desc(child, m[1], m[2]) }, m)
    end
  end)

  it('drops the old init.lua maps', function()
    expect.equality(child.fn.maparg('<Space>w', 'n'), '')
    expect.equality(child.fn.maparg('<Space>q', 'n'), '')
  end)

  it('clears hlsearch on <Esc>', function()
    child.api.nvim_buf_set_lines(0, 0, -1, false, { 'foo', 'foo' })
    child.type_keys('/foo<CR>')
    expect.equality(child.v.hlsearch, 1)
    child.type_keys('<Esc>')
    expect.equality(child.v.hlsearch, 0)
  end)

  it('searches forward with n and backward with N, whichever way the search went', function()
    child.api.nvim_buf_set_lines(0, 0, -1, false, { 'foo', 'x', 'foo', 'x', 'foo' })
    child.api.nvim_win_set_cursor(0, { 3, 0 })
    child.type_keys('?foo<CR>')
    expect.equality(child.fn.line('.'), 1)
    child.type_keys('n')
    expect.equality(child.fn.line('.'), 3)
    child.type_keys('N')
    expect.equality(child.fn.line('.'), 1)
  end)

  it('toggles the quickfix and location lists', function()
    child.fn.setqflist({ { filename = 'a', lnum = 1, text = 'x' } })
    child.fn.setloclist(0, { { filename = 'a', lnum = 1, text = 'x' } })
    child.type_keys(' xq')
    expect.equality(child.fn.getqflist({ winid = 0 }).winid ~= 0, true)
    child.type_keys(' xq')
    expect.equality(child.fn.getqflist({ winid = 0 }).winid, 0)
    child.type_keys(' xl')
    expect.equality(child.fn.getloclist(0, { winid = 0 }).winid ~= 0, true)
    child.cmd('wincmd p')
    child.type_keys(' xl')
    expect.equality(child.fn.getloclist(0, { winid = 0 }).winid, 0)
  end)

  it('keeps the selection after indenting', function()
    child.api.nvim_buf_set_lines(0, 0, -1, false, { 'a', 'b' })
    child.type_keys('Vj>')
    expect.equality(child.fn.mode(), 'V')
    expect.equality(child.api.nvim_buf_get_lines(0, 0, -1, false), { '  a', '  b' })
  end)
end)
