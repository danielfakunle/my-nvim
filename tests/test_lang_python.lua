local expect = MiniTest.expect
local helpers = require('tests.helpers')
local child = helpers.new_config_neovim()
local clean = helpers.new_clean_neovim()

before_each(function() child.setup() end)

teardown(function()
  child.stop()
  clean.stop()
end)

-- Run the resolved on_init of `name` against a fake client offering hover and code actions, then return the
-- capabilities it leaves. No server is started.
local function capabilities_after_init(name)
  return child.lua(
    [[
      local client = {
        server_capabilities = {
          hoverProvider = true,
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
  it('declares its servers, formatter, parser and tools, and does nothing when required', function()
    clean.setup()
    local declared = clean.lua([[
      local python = require('plugins.lang.python')
      local servers = vim.tbl_keys(python.servers)
      table.sort(servers)
      return {
        servers = servers,
        formatters = python.formatters,
        parsers = python.parsers,
        tools = vim.tbl_map(function(tool) return tool[1] end, python.tools),
        enabled = vim.lsp.is_enabled('ty') or vim.lsp.is_enabled('ruff'),
        formatting = package.loaded['plugins.formatting'] ~= nil,
      }
    ]])
    expect.equality(declared, {
      servers = { 'ruff', 'ty' },
      formatters = { python = { 'ruff_format' } },
      parsers = { 'python' },
      tools = { 'ty', 'ruff' },
      enabled = false,
      formatting = false,
    })
  end)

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
    'turns off hover on ruff, keeping its code actions',
    function() expect.equality(capabilities_after_init('ruff'), { hoverProvider = false, codeActionProvider = true }) end
  )

  it(
    'formats with ruff_format only',
    function() expect.equality(child.lua_get('require("plugins.formatting").registered().python'), { 'ruff_format' }) end
  )
end)
