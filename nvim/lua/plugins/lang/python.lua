-- Python: ty for types and the IDE features, ruff for lint, fixes and organize imports (see lsp/ruff.lua), and
-- conform's ruff_format for formatting. External tools: `brew install ty ruff`.

vim.lsp.enable({ 'ty', 'ruff' })

require('conform').formatters_by_ft.python = { 'ruff_format' }
