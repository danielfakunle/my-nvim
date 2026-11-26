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

-- What a started server is sent: the size of client.settings.json.schemas (what didChangeConfiguration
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
    local answer = vim.lsp.handlers['workspace/configuration'](nil, { items = { { section = 'json' } } }, ctx)
    return { #(client.settings.json.schemas or {}), #(answer[1].schemas or {}) }
  ]],
    { server }
  )
end

describe('json', function()
  it('declares its server, formatters, parsers and tool, and does nothing when required', function()
    clean.setup()
    local declared = clean.lua([[
      local json = require('plugins.lang.json')
      return {
        servers = vim.tbl_keys(json.servers),
        formatters = json.formatters,
        parsers = json.parsers,
        tools = vim.tbl_map(function(tool) return tool[1] end, json.tools),
        enabled = vim.lsp.is_enabled('jsonls'),
        loaded = vim.tbl_filter(function(name) return package.loaded[name] ~= nil end, { 'plugins.formatting', 'schemastore' }),
      }
    ]])
    expect.equality(declared, {
      servers = { 'jsonls' },
      formatters = { json = 'oxfmt_rule', jsonc = 'oxfmt_rule', json5 = 'oxfmt_rule' },
      parsers = { 'json', 'json5' },
      tools = { 'vscode-json-language-server' },
      enabled = false,
      loaded = {},
    })
  end)

  it('enables jsonls', function() expect.equality(child.lua_get('vim.lsp.is_enabled("jsonls")'), true) end)

  it("sends the server SchemaStore.nvim's catalog, loaded at server start", function()
    local count = child.lua_get('#require("schemastore").json.schemas()')
    expect.equality(count > 100, true)
    expect.equality(child.lua_get('vim.lsp.config.jsonls.settings.json'), { validate = { enable = true } })
    expect.equality(schemas_sent('jsonls'), { count, count })
  end)

  it('formats json, jsonc and json5 with the oxfmt/Prettier rule', function()
    for _, ft in ipairs({ 'json', 'jsonc', 'json5' }) do
      expect.equality({ ft, oxfmt_rule(ft) }, { ft, true })
    end
  end)
end)
