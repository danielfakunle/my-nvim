-- TOML: tombi for schema diagnostics and completion (it knows pyproject.toml, Cargo.toml and friends). The oxfmt
-- rule formats TOML with oxfmt (it never reorders keys): Prettier can't format TOML, so the rule never chooses it here.

---@type config.Feature
return {
  name = 'TOML',
  tools = { { 'tombi', brew = 'tombi', version = true, lsp = { 'tombi' } } },
  servers = { tombi = {} },
  formatters = { toml = 'oxfmt_rule' },
  parsers = { 'toml' },
}
