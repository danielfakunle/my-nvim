local expect = MiniTest.expect
local child = require('tests.helpers').new_config_neovim()

before_each(function() child.setup() end)

teardown(function() child.stop() end)

local function formatters(ft) return child.lua_get('require("plugins.formatting").registered()[...]', { ft }) end

describe('shell', function()
  it('formats sh and bash with shfmt', function()
    expect.equality(formatters('sh'), { 'shfmt' })
    expect.equality(formatters('bash'), { 'shfmt' })
  end)

  it('enables no language server', function()
    expect.equality(child.lua_get('vim.lsp.is_enabled("bashls")'), false)
    expect.equality(child.lua_get('vim.lsp.is_enabled("fish_lsp")'), false)
  end)
end)

describe('fish', function()
  it(
    'has a treesitter parser',
    function() expect.equality(child.lua_get("vim.list_contains(require('plugins.treesitter').parsers, 'fish')"), true) end
  )

  it('formats with fish_indent', function() expect.equality(formatters('fish'), { 'fish_indent' }) end)
end)
