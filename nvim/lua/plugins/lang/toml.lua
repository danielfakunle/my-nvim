-- TOML: tombi for schema diagnostics and completion (it knows pyproject.toml, Cargo.toml and friends), with its
-- formatting off. oxfmt formats TOML (it never reorders keys); Prettier can't, so the project-Prettier rule from
-- util.web_format doesn't apply here. External tools: `brew install tombi oxfmt`.

vim.lsp.config('tombi', { on_init = require('util.lsp').no_formatting })
vim.lsp.enable('tombi')

require('conform').formatters_by_ft.toml = { 'oxfmt', lsp_format = 'never' }
