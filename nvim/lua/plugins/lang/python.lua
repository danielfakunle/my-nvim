-- Python: ty for types and the IDE features, ruff for lint, fixes and organize imports, and conform's ruff_format
-- for formatting.

---@type config.Feature
return {
  name = 'Python',
  tools = {
    { 'ty', brew = 'ty', version = true, lsp = { 'ty' } },
    { 'ruff', brew = 'ruff', version = true, lsp = { 'ruff' }, formatters = { 'ruff_format' } },
  },
  servers = {
    ty = {},
    ruff = {
      -- ty owns hover (ruff's only covers noqa codes).
      on_init = function(client) client.server_capabilities.hoverProvider = false end,
    },
  },
  formatters = { python = { 'ruff_format' } },
  parsers = { 'python' },
}
