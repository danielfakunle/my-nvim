local expect = MiniTest.expect
local child = require('tests.helpers').new_config_neovim()

before_each(function() child.setup() end)

teardown(function() child.stop() end)

-- Run the resolved on_init of `server` against a fake client offering formatting, and return the capabilities
-- it leaves. No server is started.
local function capabilities_after_init(server)
  return child.lua(
    [[
    local client = { server_capabilities = { documentFormattingProvider = true, documentRangeFormattingProvider = true } }
    local on_init = vim.lsp.config[...].on_init
    for _, fn in ipairs(type(on_init) == 'table' and on_init or { on_init }) do
      fn(client, {})
    end
    return client.server_capabilities
  ]],
    { server }
  )
end

local no_formatting = { documentFormattingProvider = false, documentRangeFormattingProvider = false }

describe('toml', function()
  it('enables tombi', function() expect.equality(child.lua_get('vim.lsp.is_enabled("tombi")'), true) end)

  it('turns off LSP formatting', function() expect.equality(capabilities_after_init('tombi'), no_formatting) end)

  -- The rule never chooses Prettier for TOML (Prettier has no TOML support): see test_formatting.lua.
  it(
    'formats with the oxfmt rule',
    function() expect.equality(child.lua_get('require("plugins.formatting").registered().toml'), 'oxfmt_rule') end
  )
end)
