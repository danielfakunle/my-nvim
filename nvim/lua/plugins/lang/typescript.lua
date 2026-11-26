-- TS/JS language feature (see "TypeScript/JavaScript language feature"): JS, TS, JSX/TSX and monorepos.
--
-- - Server: TypeScript 7's native `tsc` by default; vtsls for projects on an older TypeScript (Project
--   detection's TypeScript version, util.project, chosen per file). Organize imports (<leader>co), rename file
--   (<leader>cR) and source actions (<leader>cA) come from the LSP core keymaps; refactors show in <leader>ca only
--   under vtsls.
-- - Linting: oxlint where an oxlint config exists, ESLint where an ESLint config exists (both when both do).
-- - Formatting: conform only (the oxfmt rule: oxfmt, or the project's Prettier). No LSP formatting, and the oxfmt
--   language server is never enabled. Saving only formats; fix-all stays manual (:LspOxlintFixAll,
--   :LspEslintFixAll).

-- LazyVim's inlay hints: parameter names for literals, parameter and property types, enum values.
local inlay_hints = {
  parameterNames = { enabled = 'literals', suppressWhenArgumentMatchesName = true },
  parameterTypes = { enabled = true },
  variableTypes = { enabled = false },
  propertyDeclarationTypes = { enabled = true },
  functionLikeReturnTypes = { enabled = false },
  enumMemberValues = { enabled = true },
}

---@type table<string, vim.lsp.Config>
local lspconfig_definitions = {}

-- lspconfig's own definition of server, loaded from its lsp/<server>.lua on first use and kept: vim.lsp.config[server]
-- would have our wrappers below merged in. Everything taken from it must come from this one load, as tsc's root_dir
-- caches the binary it picks per root (node_modules/.bin/tsc, tsc, tsgo, ...) for its cmd to start.
---@param server string
---@return vim.lsp.Config
local function lspconfig_definition(server)
  if not lspconfig_definitions[server] then
    local file = assert(vim.api.nvim_get_runtime_file('lsp/' .. server .. '.lua', false)[1])
    lspconfig_definitions[server] = assert(loadfile(file))()
  end
  return lspconfig_definitions[server]
end

-- A cmd that starts server as lspconfig's cmd does: with the binary its root_dir picked for the project.
---@param server string
---@return fun(dispatchers: vim.lsp.rpc.Dispatchers, config: vim.lsp.ClientConfig): vim.lsp.rpc.PublicClient
local function lspconfig_cmd(server)
  return function(dispatchers, config)
    local cmd = lspconfig_definition(server).cmd
    assert(type(cmd) == 'function', server .. ": lspconfig's cmd is not a function")
    return cmd(dispatchers, config)
  end
end

-- A root_dir that roots server as lspconfig does, only in projects whose TypeScript is legacy (older than 7) or not,
-- as asked: the tsc/vtsls choice, per file.
---@param server string
---@param legacy boolean
---@return fun(bufnr: integer, on_dir: fun(root_dir?: string))
local function root_when(server, legacy)
  return function(bufnr, on_dir)
    if require('util.project').typescript_legacy(bufnr) == legacy then
      local root_dir = lspconfig_definition(server).root_dir
      assert(type(root_dir) == 'function', server .. ": lspconfig's root_dir is not a function")
      root_dir(bufnr, on_dir)
    end
  end
end

---@type config.Feature
return {
  name = 'TypeScript/JavaScript',
  tools = {
    { 'tsc', brew = 'typescript', version = true, lsp = { 'tsc' }, note = 'TypeScript 7 language server' },
    { 'vtsls', brew = 'vtsls', version = true, lsp = { 'vtsls' }, note = 'projects on TypeScript < 7' },
    { 'oxlint', brew = 'oxlint', version = true, lsp = { 'oxlint' } },
    { 'vscode-eslint-language-server', brew = 'vscode-langservers-extracted', lsp = { 'eslint' } },
    { 'eslint', project = true, note = "the ESLint server uses the project's eslint" },
  },
  servers = {
    tsc = {
      root_dir = root_when('tsc', false),
      cmd = lspconfig_cmd('tsc'),
      settings = { ['js/ts'] = { inlayHints = inlay_hints } },
    },
    vtsls = {
      root_dir = root_when('vtsls', true),
      settings = {
        vtsls = { autoUseWorkspaceTsdk = true },
        typescript = { inlayHints = inlay_hints },
        javascript = { inlayHints = inlay_hints },
      },
    },
    oxlint = {
      -- Only where an oxlint config exists (lspconfig attaches to every JS/TS buffer), preferring the repo's
      -- top-level one (Project detection's oxlint root).
      root_dir = function(bufnr, on_dir)
        local root = require('util.project').oxlint_root(bufnr)
        if root then on_dir(root) end
      end,
      settings = { fixKind = 'all' },
    },
    -- As lspconfig ships it: it attaches only where an ESLint config exists.
    eslint = {},
  },
  formatters = {
    javascript = 'oxfmt_rule',
    javascriptreact = 'oxfmt_rule',
    typescript = 'oxfmt_rule',
    typescriptreact = 'oxfmt_rule',
  },
  parsers = { 'javascript', 'jsdoc', 'tsx', 'typescript' },
}
