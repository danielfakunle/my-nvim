-- YAML: yamlls validates against SchemaStore.nvim's catalog (pinned by the lockfile; the server fetches each schema
-- the first time a file needs it) instead of the server's own catalog, on top of lspconfig's settings (telemetry
-- off). Formatting is conform's (the oxfmt rule).

---@type config.Feature
return {
  name = 'YAML',
  tools = { { 'yaml-language-server', brew = 'yaml-language-server', lsp = { 'yamlls' } } },
  servers = {
    yamlls = {
      -- In place: the client already holds this settings table, and a replacement would never reach the server.
      before_init = function(_, config)
        local yaml = config.settings.yaml --[[@as table]]
        yaml.schemas = require('schemastore').yaml.schemas()
      end,
      settings = { yaml = { schemaStore = { enable = false, url = '' } } },
    },
  },
  formatters = { yaml = 'oxfmt_rule' },
  parsers = { 'yaml' },
}
