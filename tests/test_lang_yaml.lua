local expect = MiniTest.expect
local helpers = require('tests.helpers')
local child = helpers.new_config_neovim()
local clean = helpers.new_clean_neovim()

before_each(function() child.setup() end)

teardown(function()
  child.stop()
  clean.stop()
end)

-- Whether ft is registered with the oxfmt rule.
local function oxfmt_rule(ft)
  return child.lua_get('require("plugins.formatting").registered()[...] == "oxfmt_rule"', { ft })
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
  it('declares its server, formatter, parser and tool, and does nothing when required', function()
    clean.setup()
    local declared = clean.lua([[
      local yaml = require('plugins.lang.yaml')
      return {
        servers = vim.tbl_keys(yaml.servers),
        formatters = yaml.formatters,
        parsers = yaml.parsers,
        tools = vim.tbl_map(function(tool) return tool[1] end, yaml.tools),
        enabled = vim.lsp.is_enabled('yamlls'),
        loaded = vim.tbl_filter(function(name) return package.loaded[name] ~= nil end, { 'plugins.formatting', 'schemastore' }),
      }
    ]])
    expect.equality(declared, {
      servers = { 'yamlls' },
      formatters = { yaml = 'oxfmt_rule' },
      parsers = { 'yaml' },
      tools = { 'yaml-language-server' },
      enabled = false,
      loaded = {},
    })
  end)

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

  it('formats with the oxfmt/Prettier rule', function() expect.equality(oxfmt_rule('yaml'), true) end)
end)
