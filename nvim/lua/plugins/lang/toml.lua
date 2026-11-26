-- TOML: tombi for schema diagnostics and completion (it knows pyproject.toml, Cargo.toml and friends), with its
-- formatting off. The oxfmt rule formats TOML with oxfmt (it never reorders keys): Prettier can't format TOML, so the
-- rule never chooses it here. External tools: `brew install tombi oxfmt`.

vim.lsp.config('tombi', { on_init = require('util.lsp').no_formatting })
vim.lsp.enable('tombi')

require('plugins.formatting').register({ toml = 'oxfmt_rule' })
