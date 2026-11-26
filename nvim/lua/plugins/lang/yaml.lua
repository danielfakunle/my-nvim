-- YAML: yamlls validates against SchemaStore.nvim's catalog (pinned by the lockfile; the server fetches each schema
-- the first time a file needs it) instead of the server's own catalog, on top of lspconfig's settings (telemetry
-- off). Formatting is conform's (the oxfmt rule), so the server's formatter is off; this on_init also replaces
-- lspconfig's, which forces the formatting capability on.
-- External tool: `brew install yaml-language-server`.

-- Also added by the JSON feature: each language feature is self-contained, and a second add is a no-op.
vim.pack.add({ 'https://github.com/b0o/SchemaStore.nvim' }, { confirm = false })

vim.lsp.config('yamlls', {
  -- In place: the client already holds this settings table, and a replacement would never reach the server.
  before_init = function(_, config) config.settings.yaml.schemas = require('schemastore').yaml.schemas() end,
  on_init = require('util.lsp').no_formatting,
  settings = { yaml = { format = { enable = false }, schemaStore = { enable = false, url = '' } } },
})

vim.lsp.enable('yamlls')

require('plugins.formatting').register({ yaml = 'oxfmt_rule' })
