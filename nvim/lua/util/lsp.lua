-- Small helpers shared by the language features' server configs.
local M = {}

-- on_init for a server whose filetypes conform formats (see "Formatter and linter per language"): never format
-- through it, not even as conform's fallback.
---@param client vim.lsp.Client
function M.no_formatting(client)
  client.server_capabilities.documentFormattingProvider = false
  client.server_capabilities.documentRangeFormattingProvider = false
end

return M
