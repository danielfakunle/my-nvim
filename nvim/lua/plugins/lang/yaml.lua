-- YAML: yamlls validates against SchemaStore.nvim's catalog (pinned by the lockfile; the server fetches each schema
-- the first time a file needs it) instead of the server's own catalog, on top of lspconfig's settings (telemetry
-- off). Formatting is conform's (the oxfmt rule).
-- External tool: `brew install yaml-language-server`.

vim.lsp.config('yamlls', {
  -- In place: the client already holds this settings table, and a replacement would never reach the server.
  before_init = function(_, config) config.settings.yaml.schemas = require('schemastore').yaml.schemas() end,
  settings = { yaml = { schemaStore = { enable = false, url = '' } } },
})

vim.lsp.enable('yamlls')

require('plugins.formatting').register({ yaml = 'oxfmt_rule' })
