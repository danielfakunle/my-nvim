-- TS/JS language feature (see "TypeScript/JavaScript language feature"): JS, TS, JSX/TSX and monorepos.
--
-- - Server: TypeScript 7's native `tsc` by default; vtsls for projects on an older TypeScript (util.ts_version,
--   chosen per file). Organize imports (<leader>co), rename file (<leader>cR) and source actions (<leader>cA) come
--   from the LSP core keymaps; refactors show in <leader>ca only under vtsls.
-- - Linting: oxlint where an oxlint config exists, ESLint where an ESLint config exists (both when both do).
-- - Formatting: conform only (util.web_format: oxfmt, or the project's Prettier). No LSP formatting, and the oxfmt
--   language server is never enabled. Saving only formats; fix-all stays manual (:LspOxlintFixAll,
--   :LspEslintFixAll).
-- - Parsers (javascript, typescript, tsx, jsdoc) are listed in plugins/treesitter.lua.
--
-- External tools: `brew install typescript vtsls oxlint oxfmt vscode-langservers-extracted`. Prettier and eslint
-- are project tools, used only when the project installs them.

local ts_version = require('util.ts_version')

---@param client vim.lsp.Client
local function no_formatting(client)
  client.server_capabilities.documentFormattingProvider = false
  client.server_capabilities.documentRangeFormattingProvider = false
end

-- LazyVim's inlay hints: parameter names for literals, parameter and property types, enum values.
local inlay_hints = {
  parameterNames = { enabled = 'literals', suppressWhenArgumentMatchesName = true },
  parameterTypes = { enabled = true },
  variableTypes = { enabled = false },
  propertyDeclarationTypes = { enabled = true },
  functionLikeReturnTypes = { enabled = false },
  enumMemberValues = { enabled = true },
}

-- Both root_dirs wrap lspconfig's, so its project-root and binary detection (tsc's bin_cache) still apply.
local tsc_root = assert(vim.lsp.config.tsc.root_dir) --[[@as fun(bufnr: integer, on_dir: fun(root_dir?: string))]]
local vtsls_root = assert(vim.lsp.config.vtsls.root_dir) --[[@as fun(bufnr: integer, on_dir: fun(root_dir?: string))]]

vim.lsp.config('tsc', {
  root_dir = function(bufnr, on_dir)
    if not ts_version.legacy(bufnr) then tsc_root(bufnr, on_dir) end
  end,
  on_init = no_formatting,
  settings = { ['js/ts'] = { inlayHints = inlay_hints } },
})

vim.lsp.config('vtsls', {
  root_dir = function(bufnr, on_dir)
    if ts_version.legacy(bufnr) then vtsls_root(bufnr, on_dir) end
  end,
  on_init = no_formatting,
  settings = {
    vtsls = { autoUseWorkspaceTsdk = true },
    typescript = { inlayHints = inlay_hints },
    javascript = { inlayHints = inlay_hints },
  },
})

-- Only where an oxlint config exists (lspconfig attaches to every JS/TS buffer), preferring the repo's top-level one.
local oxlint_configs = { '.oxlintrc.json', '.oxlintrc.jsonc', 'oxlint.config.ts' }
vim.lsp.config('oxlint', {
  root_dir = function(bufnr, on_dir)
    local git = vim.fs.root(bufnr, '.git')
    local top = git
      and vim.iter(oxlint_configs):any(function(name) return vim.uv.fs_stat(git .. '/' .. name) ~= nil end)
      and git
    local root = top or vim.fs.root(bufnr, oxlint_configs)
    if root then on_dir(root) end
  end,
  settings = { fixKind = 'all' },
})

-- As lspconfig ships it (attaches only where an ESLint config exists), minus formatting.
vim.lsp.config('eslint', { on_init = no_formatting, settings = { format = false } })

vim.lsp.enable({ 'tsc', 'vtsls', 'oxlint', 'eslint' })

require('util.web_format').register({ 'javascript', 'javascriptreact', 'typescript', 'typescriptreact' })
