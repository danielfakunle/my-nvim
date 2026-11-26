local expect = MiniTest.expect
local helpers = require('tests.helpers')
local child = helpers.new_config_neovim()
local clean = helpers.new_clean_neovim()

before_each(function() child.setup() end)

teardown(function()
  child.stop()
  clean.stop()
end)

describe('toml', function()
  it('declares its server, formatter, parser and tools, and does nothing when required', function()
    clean.setup()
    local declared = clean.lua([[
      local toml = require('plugins.lang.toml')
      return {
        servers = toml.servers,
        formatters = toml.formatters,
        parsers = toml.parsers,
        tools = vim.tbl_map(function(tool) return tool[1] end, toml.tools),
        setup = toml.setup ~= nil,
        enabled = vim.lsp.is_enabled('tombi'),
        formatting = package.loaded['plugins.formatting'] ~= nil,
      }
    ]])
    expect.equality(declared, {
      servers = { tombi = {} },
      formatters = { toml = 'oxfmt_rule' },
      parsers = { 'toml' },
      tools = { 'tombi' },
      setup = false,
      enabled = false,
      formatting = false,
    })
  end)

  it('enables tombi', function() expect.equality(child.lua_get('vim.lsp.is_enabled("tombi")'), true) end)

  it(
    "keeps lspconfig's definition",
    function() expect.equality(child.lua_get('vim.lsp.config.tombi.cmd'), { 'tombi', 'lsp' }) end
  )

  -- The rule never chooses Prettier for TOML (Prettier has no TOML support): see test_formatting.lua.
  it(
    'formats with the oxfmt rule',
    function() expect.equality(child.lua_get('require("plugins.formatting").registered().toml'), 'oxfmt_rule') end
  )

  it(
    'has the toml parser',
    function() expect.equality(child.lua_get('pcall(vim.treesitter.language.add, "toml")'), true) end
  )
end)
