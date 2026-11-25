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

-- What a started server is sent: the size of client.settings.yaml.schemas (what didChangeConfiguration
-- sends) and of the schemas in the answer to its workspace/configuration request. The server is an in-process fake.
local function schemas_sent(server)
  return child.lua(
    [[
    local config = vim.lsp.config[...]
    config.root_dir = vim.fn.getcwd()
    config.cmd = function(dispatchers)
      local closing = false
      return {
        request = function(method, _, callback)
          callback(nil, method == 'initialize' and { capabilities = {} } or vim.NIL)
          return true, 1
        end,
        notify = function(method)
          if method == 'exit' then dispatchers.on_exit(0, 15) end
          return true
        end,
        is_closing = function() return closing end,
        terminate = function() closing = true end,
      }
    end
    local id = assert(vim.lsp.start(config, { attach = false }))
    local client = assert(vim.lsp.get_client_by_id(id))
    local ctx = { client_id = id, method = 'workspace/configuration' }
    local answer = vim.lsp.handlers['workspace/configuration'](nil, { items = { { section = 'yaml' } } }, ctx)
    return { vim.tbl_count(client.settings.yaml.schemas or {}), vim.tbl_count(answer[1].schemas or {}) }
  ]],
    { server }
  )
end

describe('yaml', function()
  it('enables yamlls', function() expect.equality(child.lua_get('vim.lsp.is_enabled("yamlls")'), true) end)

  it("sends the server SchemaStore.nvim's catalog, not the server's own", function()
    local count = child.lua_get('vim.tbl_count(require("schemastore").yaml.schemas())')
    expect.equality(count > 100, true)
    expect.equality(child.lua_get('vim.lsp.config.yamlls.settings.yaml.schemaStore'), { enable = false, url = '' })
    expect.equality(child.lua_get('vim.lsp.config.yamlls.settings.yaml.schemas'), vim.NIL)
    expect.equality(schemas_sent('yamlls'), { count, count })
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
