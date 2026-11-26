local expect = MiniTest.expect
local helpers = require('tests.helpers')
local child = helpers.new_config_neovim()
local clean = helpers.new_clean_neovim()

before_each(function() child.setup() end)

teardown(function()
  child.stop()
  clean.stop()
end)

local function formatters(ft) return child.lua_get('require("plugins.formatting").registered()[...]', { ft }) end

describe('shell', function()
  it('declares its formatters, parsers and tools, and does nothing when required', function()
    clean.setup()
    local declared = clean.lua([[
      local shell = require('plugins.lang.shell')
      return {
        servers = shell.servers or vim.NIL,
        formatters = shell.formatters,
        parsers = shell.parsers,
        tools = vim.tbl_map(function(tool) return tool[1] end, shell.tools),
        setup = shell.setup ~= nil,
        formatting = package.loaded['plugins.formatting'] ~= nil,
      }
    ]])
    expect.equality(declared, {
      servers = vim.NIL,
      formatters = { sh = { 'shfmt' }, bash = { 'shfmt' }, fish = { 'fish_indent' } },
      parsers = { 'bash', 'fish' },
      tools = { 'shfmt', 'fish_indent' },
      setup = false,
      formatting = false,
    })
  end)

  it('formats sh and bash with shfmt', function()
    expect.equality(formatters('sh'), { 'shfmt' })
    expect.equality(formatters('bash'), { 'shfmt' })
  end)

  it('enables no language server', function()
    expect.equality(child.lua_get('vim.lsp.is_enabled("bashls")'), false)
    expect.equality(child.lua_get('vim.lsp.is_enabled("fish_lsp")'), false)
  end)

  it(
    'has the bash parser',
    function() expect.equality(child.lua_get('pcall(vim.treesitter.language.add, "bash")'), true) end
  )
end)

describe('fish', function()
  it(
    'has the fish parser',
    function() expect.equality(child.lua_get('pcall(vim.treesitter.language.add, "fish")'), true) end
  )

  it('formats with fish_indent', function() expect.equality(formatters('fish'), { 'fish_indent' }) end)
end)
