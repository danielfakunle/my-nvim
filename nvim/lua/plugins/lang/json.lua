-- JSON (json, jsonc, json5): jsonls validates against SchemaStore.nvim's catalog, which the lockfile pins (so it
-- works offline). Formatting is conform's (util.web_format: oxfmt, or the project's Prettier), never jsonls'.
-- External tool: `brew install vscode-langservers-extracted` (also the CSS, HTML and ESLint servers).

vim.pack.add({ 'https://github.com/b0o/SchemaStore.nvim' }, { confirm = false })

vim.lsp.config('jsonls', {
  -- The catalog is large, so it's loaded when a server starts, not at startup.
  before_init = function(_, config)
    config.settings = vim.tbl_deep_extend('force', config.settings or {}, {
      json = { schemas = require('schemastore').json.schemas() },
    })
  end,
  init_options = { provideFormatter = false },
  on_init = require('util.lsp').no_formatting,
  settings = { json = { validate = { enable = true } } },
})

vim.lsp.enable('jsonls')

require('util.web_format').register({ 'json', 'jsonc', 'json5' })
