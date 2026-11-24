-- YAML: yamlls validates against SchemaStore.nvim's catalog (lockfile-pinned, offline) instead of fetching its
-- own, on top of lspconfig's settings (telemetry off). Formatting is conform's (util.web_format), so the server's
-- formatter is off; this on_init also replaces lspconfig's, which forces the formatting capability on.
-- External tool: `brew install yaml-language-server`.

vim.pack.add({ 'https://github.com/b0o/SchemaStore.nvim' }, { confirm = false })

vim.lsp.config('yamlls', {
  before_init = function(_, config)
    config.settings = vim.tbl_deep_extend('force', config.settings or {}, {
      yaml = { schemas = require('schemastore').yaml.schemas() },
    })
  end,
  on_init = require('util.lsp').no_formatting,
  settings = { yaml = { format = { enable = false }, schemaStore = { enable = false, url = '' } } },
})

vim.lsp.enable('yamlls')

require('util.web_format').register({ 'yaml' })
