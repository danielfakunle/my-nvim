local expect = MiniTest.expect
local child = require('tests.helpers').new_config_neovim()

before_each(function() child.setup() end)

teardown(function() child.stop() end)

describe('toml', function()
  it('enables tombi', function() expect.equality(child.lua_get('vim.lsp.is_enabled("tombi")'), true) end)

  -- The rule never chooses Prettier for TOML (Prettier has no TOML support): see test_formatting.lua.
  it(
    'formats with the oxfmt rule',
    function() expect.equality(child.lua_get('require("plugins.formatting").registered().toml'), 'oxfmt_rule') end
  )
end)
