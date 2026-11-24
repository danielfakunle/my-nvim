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

describe('yaml', function()
  it('enables yamlls', function() expect.equality(child.lua_get('vim.lsp.is_enabled("yamlls")'), true) end)

  it("uses SchemaStore.nvim's catalog, not the server's own", function()
    local settings = settings_after_before_init('yamlls')
    expect.equality(settings.yaml.schemaStore, { enable = false, url = '' })
    expect.equality(
      vim.tbl_count(settings.yaml.schemas),
      child.lua_get('vim.tbl_count(require("schemastore").yaml.schemas())')
    )
    expect.equality(vim.tbl_count(settings.yaml.schemas) > 100, true)
  end)

  it(
    "keeps lspconfig's settings",
    function()
      expect.equality(child.lua_get('vim.lsp.config.yamlls.settings.redhat'), { telemetry = { enabled = false } })
    end
  )

  it("turns off formatting, overriding lspconfig's on_init", function()
    expect.equality(capabilities_after_init('yamlls'), no_formatting)
    expect.equality(child.lua_get('vim.lsp.config.yamlls.settings.yaml.format'), { enable = false })
  end)

  it('formats with the oxfmt/Prettier rule', function() expect.equality(web_format('yaml'), true) end)
end)
