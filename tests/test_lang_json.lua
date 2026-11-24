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

-- Whether conform formats ft with util.web_format's oxfmt/Prettier rule.
local function web_format(ft)
  return child.lua_get('require("conform").formatters_by_ft[...] == require("util.web_format").formatters', { ft })
end

-- The settings a server's before_init leaves on a copy of its resolved config (as at server start).
local function settings_after_before_init(server)
  return child.lua(
    [[
    local config = vim.deepcopy(vim.lsp.config[...])
    config.before_init({}, config)
    return config.settings
  ]],
    { server }
  )
end

describe('json', function()
  it('enables jsonls', function() expect.equality(child.lua_get('vim.lsp.is_enabled("jsonls")'), true) end)

  it("validates against SchemaStore.nvim's catalog, loaded at server start", function()
    local settings = settings_after_before_init('jsonls')
    expect.equality(settings.json.validate, { enable = true })
    expect.equality(#settings.json.schemas, child.lua_get('#require("schemastore").json.schemas()'))
    expect.equality(#settings.json.schemas > 100, true)
    expect.equality(child.lua_get('vim.lsp.config.jsonls.settings.json.schemas'), vim.NIL)
  end)

  it('turns off LSP formatting', function()
    expect.equality(capabilities_after_init('jsonls'), no_formatting)
    expect.equality(child.lua_get('vim.lsp.config.jsonls.init_options.provideFormatter'), false)
  end)

  it('formats json, jsonc and json5 with the oxfmt/Prettier rule', function()
    for _, ft in ipairs({ 'json', 'jsonc', 'json5' }) do
      expect.equality({ ft, web_format(ft) }, { ft, true })
    end
  end)
end)
