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

---@type table<string, fun(bufnr: integer, on_dir: fun(root_dir?: string))>
local lspconfig_roots = {}

-- lspconfig's own root_dir for server (its project-root and binary detection), read from its lsp/<server>.lua on
-- first use. vim.lsp.config[server].root_dir would be the wrapper below, once our config is merged in.
---@param server string
local function lspconfig_root(server)
  if not lspconfig_roots[server] then
    local file = assert(vim.api.nvim_get_runtime_file('lsp/' .. server .. '.lua', false)[1])
    lspconfig_roots[server] = assert(assert(loadfile(file))().root_dir)
  end
  return lspconfig_roots[server]
end

-- Only where an oxlint config exists (lspconfig attaches to every JS/TS buffer), preferring the repo's top-level one.
local oxlint_configs = { '.oxlintrc.json', '.oxlintrc.jsonc', 'oxlint.config.ts' }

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
      root_dir = function(bufnr, on_dir)
        if not require('util.project').typescript_legacy(bufnr) then lspconfig_root('tsc')(bufnr, on_dir) end
      end,
      settings = { ['js/ts'] = { inlayHints = inlay_hints } },
    },
    vtsls = {
      root_dir = function(bufnr, on_dir)
        if require('util.project').typescript_legacy(bufnr) then lspconfig_root('vtsls')(bufnr, on_dir) end
      end,
      settings = {
        vtsls = { autoUseWorkspaceTsdk = true },
        typescript = { inlayHints = inlay_hints },
        javascript = { inlayHints = inlay_hints },
      },
    },
    oxlint = {
      root_dir = function(bufnr, on_dir)
        local git = vim.fs.root(bufnr, '.git')
        local top = git
          and vim.iter(oxlint_configs):any(function(name) return vim.uv.fs_stat(git .. '/' .. name) ~= nil end)
          and git
        local root = top or vim.fs.root(bufnr, oxlint_configs)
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
