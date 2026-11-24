-- ruff: lint diagnostics, quick fixes and organize imports. ty owns hover (ruff's only covers noqa codes), and
-- conform's ruff_format owns formatting. See "Language server settings per language feature".
---@type vim.lsp.Config
return {
  on_init = function(client)
    local caps = client.server_capabilities
    caps.hoverProvider = false
    caps.documentFormattingProvider = false
    caps.documentRangeFormattingProvider = false
  end,
}
