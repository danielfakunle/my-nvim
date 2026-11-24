local expect = MiniTest.expect
local child = require('tests.helpers').new_config_neovim()

before_each(function() child.setup() end)

teardown(function() child.stop() end)

local function desc(mode, lhs)
  return child.lua('local lhs, mode = ...; return vim.fn.maparg(lhs, mode, false, true).desc', { lhs, mode })
end

describe('icons', function()
  it('sets up mini.icons', function() expect.equality(child.lua_get('_G.MiniIcons ~= nil'), true) end)

  it('stands in for nvim-web-devicons', function()
    expect.equality(child.lua_get('package.loaded["nvim-web-devicons"] == nil'), true)
    local icon = child.lua_get('require("nvim-web-devicons").get_icon("init.lua")')
    expect.equality(icon, child.lua_get('MiniIcons.get("file", "init.lua")'))
  end)
end)

describe('statusline and tabline', function()
  it(
    'draws the statusline with mini.statusline',
    function() expect.equality(child.o.statusline:find('MiniStatusline', 1, true) ~= nil, true) end
  )

  it(
    'draws the tabline with mini.tabline',
    function() expect.equality(child.o.tabline:find('MiniTabline', 1, true) ~= nil, true) end
  )
end)

describe('clue', function()
  it('triggers on the decided keys', function()
    local triggers = child.lua_get('MiniClue.config.triggers')
    expect.equality(triggers, {
      { mode = { 'n', 'x' }, keys = '<Leader>' },
      { mode = { 'n', 'x' }, keys = 'g' },
      { mode = { 'n', 'x' }, keys = 'z' },
      { mode = 'n', keys = '[' },
      { mode = 'n', keys = ']' },
      { mode = { 'n', 'x' }, keys = "'" },
      { mode = { 'n', 'x' }, keys = '`' },
      { mode = { 'n', 'x' }, keys = '"' },
      { mode = 'i', keys = '<C-r>' },
      { mode = 'n', keys = '<C-w>' },
    })
  end)

  it('labels the groups', function()
    local groups = child.lua([[
      local ret = {}
      local function walk(clues)
        for _, clue in ipairs(clues) do
          if clue.keys == nil then
            walk(clue)
          elseif vim.tbl_contains(type(clue.mode) == 'table' and clue.mode or { clue.mode }, 'n') then
            if vim.startswith(clue.keys, '<Leader>') or clue.keys == 'gs' then ret[clue.keys] = clue.desc end
          end
        end
      end
      walk(MiniClue.config.clues)
      return ret
    ]])
    expect.equality(groups, {
      ['<Leader><Tab>'] = '+tabs',
      ['<Leader>a'] = '+ai',
      ['<Leader>b'] = '+buffer',
      ['<Leader>c'] = '+code',
      ['<Leader>f'] = '+file/find',
      ['<Leader>g'] = '+git',
      ['<Leader>gh'] = '+hunks',
      ['<Leader>q'] = '+quit',
      ['<Leader>s'] = '+search',
      ['<Leader>u'] = '+ui',
      ['<Leader>x'] = '+diagnostics/quickfix',
      gs = '+surround',
    })
  end)

  it(
    'maps the triggers in the current buffer',
    function() expect.equality(child.lua_get('vim.fn.maparg(" ", "n", false, true).buffer'), 1) end
  )
end)

describe('toggles', function()
  it('maps the ui toggles', function()
    local expected = {
      { 'n', '<Space>us', 'Toggle Spelling' },
      { 'n', '<Space>uw', 'Toggle Wrap' },
      { 'n', '<Space>uL', 'Toggle Relative Number' },
      { 'n', '<Space>ul', 'Toggle Line Numbers' },
      { 'n', '<Space>ud', 'Toggle Diagnostics' },
      { 'n', '<Space>uh', 'Toggle Inlay Hints' },
      { 'n', '<Space>uc', 'Toggle Conceal Level' },
      { 'n', '<Space>uA', 'Toggle Tabline' },
      { 'n', '<Space>uT', 'Toggle Treesitter Highlight' },
      { 'n', '<Space>ub', 'Toggle Dark Background' },
    }
    for _, m in ipairs(expected) do
      expect.equality({ m[1], m[2], desc(m[1], m[2]) }, m)
    end
  end)

  it('leaves autoformat and gitsigns toggles to their builds', function()
    expect.equality(child.fn.maparg('<Space>uf', 'n'), '')
    expect.equality(child.fn.maparg('<Space>uF', 'n'), '')
    expect.equality(child.fn.maparg('<Space>uG', 'n'), '')
  end)

  it('flips options through the leader trigger', function()
    child.type_keys(' us')
    expect.equality(child.wo.spell, true)
    child.type_keys(' us')
    expect.equality(child.wo.spell, false)

    local tabline = child.o.showtabline
    child.type_keys(' uA')
    expect.equality(child.o.showtabline, 0)
    child.type_keys(' uA')
    expect.equality(child.o.showtabline, tabline)

    local background = child.o.background
    child.type_keys(' ub')
    expect.equality(child.o.background, background == 'dark' and 'light' or 'dark')
  end)
end)
