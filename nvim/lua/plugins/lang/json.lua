-- JSON (json, jsonc, json5): jsonls validates against SchemaStore.nvim's catalog. The lockfile pins the catalog;
-- the server fetches each schema the first time a file needs it. Formatting is conform's (the oxfmt rule: oxfmt,
-- or the project's Prettier), never jsonls'.
-- External tool: `brew install vscode-langservers-extracted` (also the CSS, HTML and ESLint servers).

-- Also added by the YAML feature: each language feature is self-contained, and a second add is a no-op.
vim.pack.add({ 'https://github.com/b0o/SchemaStore.nvim' }, { confirm = false })

vim.lsp.config('jsonls', {
  -- The catalog is large, so it's loaded when a server starts, not at startup. In place: the client already holds
  -- this settings table, and a replacement would never reach the server.
  before_init = function(_, config) config.settings.json.schemas = require('schemastore').json.schemas() end,
  init_options = { provideFormatter = false },
  on_init = require('util.lsp').no_formatting,
  settings = { json = { validate = { enable = true } } },
})

vim.lsp.enable('jsonls')

require('plugins.formatting').register({
  json = 'oxfmt_rule',
  jsonc = 'oxfmt_rule',
  json5 = 'oxfmt_rule',
})
