local expect = MiniTest.expect
local child = require('tests.helpers').new_config_neovim()

before_each(function() child.setup() end)

teardown(function() child.stop() end)

-- Run the resolved on_init of `name` against a fake client offering hover and formatting, then return the
-- capabilities it leaves. No server is started.
local function capabilities_after_init(name)
  return child.lua(
    [[
      local client = {
        server_capabilities = {
          hoverProvider = true,
          documentFormattingProvider = true,
          documentRangeFormattingProvider = true,
          codeActionProvider = true,
        },
      }
      local on_init = vim.lsp.config[...].on_init
      for _, fn in ipairs(type(on_init) == 'table' and on_init or { on_init }) do
        fn(client, {})
      end
      return client.server_capabilities
    ]],
    { name }
  )
end

describe('python', function()
  it('enables ty and ruff', function()
    expect.equality(child.lua_get('vim.lsp.is_enabled("ty")'), true)
    expect.equality(child.lua_get('vim.lsp.is_enabled("ruff")'), true)
  end)

  it('keeps the lspconfig definitions', function()
    expect.equality(child.lua_get('vim.lsp.config.ty.cmd'), { 'ty', 'server' })
    expect.equality(child.lua_get('vim.lsp.config.ruff.cmd'), { 'ruff', 'server' })
  end)

  it('leaves ty on its defaults', function()
    expect.equality(child.lua_get('vim.lsp.config.ty.on_init'), vim.NIL)
    expect.equality(child.lua_get('vim.lsp.config.ty.settings'), vim.NIL)
  end)

  it(
    'turns off hover and formatting on ruff, keeping its code actions',
    function()
      expect.equality(capabilities_after_init('ruff'), {
        hoverProvider = false,
        documentFormattingProvider = false,
        documentRangeFormattingProvider = false,
        codeActionProvider = true,
      })
    end
  )

  it(
    'formats with ruff_format only',
    function() expect.equality(child.lua_get('require("plugins.formatting").registered().python'), { 'ruff_format' }) end
  )
end)
