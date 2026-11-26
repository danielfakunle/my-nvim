-- Python: ty for types and the IDE features, ruff for lint, fixes and organize imports, and conform's ruff_format
-- for formatting. External tools: `brew install ty ruff`.

vim.lsp.config('ruff', {
  -- ty owns hover (ruff's only covers noqa codes), and conform's ruff_format owns formatting.
  on_init = function(client)
    client.server_capabilities.hoverProvider = false
    require('util.lsp').no_formatting(client)
  end,
})

vim.lsp.enable({ 'ty', 'ruff' })

require('plugins.formatting').register({ python = { 'ruff_format' } })
