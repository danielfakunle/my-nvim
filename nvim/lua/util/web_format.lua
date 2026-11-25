-- The formatter rule for every filetype oxfmt covers (see "Formatter and linter per language"): oxfmt by default,
-- the project's own Prettier when the project has a Prettier config and no oxfmt config. In a monorepo the nearer
-- config wins (a package's .prettierrc beats a repo-wide oxfmt config, and the other way round); oxfmt wins a tie. Prettier is a project
-- tool: when it isn't installed in node_modules the file isn't formatted, and a warning says so (never a quiet
-- switch to oxfmt, which would reflow to 100 columns). LSP formatting never stands in on these filetypes.

local M = {}

local oxfmt_configs = { '.oxfmtrc.json', '.oxfmtrc.jsonc', 'oxfmt.config.ts', 'oxfmt.config.mts' }

---@type table<string, true> Prettier roots already warned about.
local warned = {}

---@param ctx conform.Context
---@return string? root The directory holding the nearest Prettier config (conform's prettier `cwd` markers).
local function prettier_root(ctx)
  local prettier = require('conform.formatters.prettier')
  return prettier.cwd(prettier, ctx)
end

---@param dir string
local function prettier_installed(dir)
  for parent in vim.fs.parents(dir .. '/_') do
    if vim.fn.executable(parent .. '/node_modules/.bin/prettier') == 1 then return true end
  end
  return false
end

-- conform's formatters_by_ft entry for buf.
---@param buf integer
---@return conform.FiletypeFormatterInternal
function M.formatters(buf)
  local name = vim.api.nvim_buf_get_name(buf)
  local dir = name ~= '' and vim.fs.dirname(vim.fs.normalize(vim.fs.abspath(name))) or assert(vim.uv.cwd())
  local ctx = { buf = buf, filename = name, dirname = dir, shiftwidth = vim.bo[buf].shiftwidth }
  local root, oxfmt_root = prettier_root(ctx), vim.fs.root(dir, oxfmt_configs)
  -- Both are ancestors of dir, so the longer path is the nearer one.
  if not root or (oxfmt_root and #oxfmt_root >= #root) then return { 'oxfmt', lsp_format = 'never' } end
  if prettier_installed(dir) then return { 'prettier', lsp_format = 'never' } end

  if not warned[root] then
    warned[root] = true
    vim.notify(
      ("Not formatting: %s has a Prettier config but Prettier is not installed (run your package manager's install)"):format(
        root
      ),
      vim.log.levels.WARN
    )
  end
  return { lsp_format = 'never', quiet = true }
end

-- Use the rule for each of the filetypes.
---@param filetypes string[]
function M.register(filetypes)
  local by_ft = require('conform').formatters_by_ft
  for _, ft in ipairs(filetypes) do
    by_ft[ft] = M.formatters
  end
end

return M
