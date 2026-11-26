-- JSON (json, jsonc, json5): jsonls validates against SchemaStore.nvim's catalog. The lockfile pins the catalog;
-- the server fetches each schema the first time a file needs it. Formatting is conform's (the oxfmt rule: oxfmt,
-- or the project's Prettier), never jsonls'.

---@type config.Feature
return {
  name = 'JSON',
  tools = {
    -- vscode-langservers-extracted also has the CSS, HTML and ESLint servers.
    { 'vscode-json-language-server', brew = 'vscode-langservers-extracted', lsp = { 'jsonls' } },
  },
  servers = {
    jsonls = {
      -- The catalog is large, so it's loaded when a server starts, not at startup. In place: the client already
      -- holds this settings table, and a replacement would never reach the server. So settings.json must exist for
      -- before_init to write into.
      before_init = function(_, config)
        local json = config.settings.json --[[@as table]]
        json.schemas = require('schemastore').json.schemas()
      end,
      settings = { json = {} },
    },
  },
  formatters = { json = 'oxfmt_rule', jsonc = 'oxfmt_rule', json5 = 'oxfmt_rule' },
  parsers = { 'json', 'json5' }, -- no jsonc parser exists: json covers it
}
