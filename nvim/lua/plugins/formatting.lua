-- Formatting: conform formats on save (synchronously, under the vim.g/vim.b.autoformat switches), on <leader>cf and
-- through gq. See "Formatter and linter per language". This module owns which formatters each filetype uses: every
-- Language feature registers its filetypes through M.register(), either with fixed formatters or with the oxfmt rule.
-- Registered filetypes never use LSP formatting, so no server needs its formatting switched off; filetypes nobody
-- registers use an attached LSP's formatting.

local M = {
  name = 'Formatting (the oxfmt rule)',
  -- The oxfmt rule's tools.
  tools = {
    { 'oxfmt', brew = 'oxfmt', version = true, formatters = { 'oxfmt' } },
    {
      'prettier',
      project = true,
      formatters = { 'prettier' },
      note = 'replaces oxfmt where the project has a Prettier config',
    },
  },
}

-- The autoformat switches, as in LazyVim: vim.b.autoformat when set, else vim.g.autoformat, on unless false.
---@param buf? integer Defaults to the current buffer.
---@return boolean
local function autoformat(buf)
  buf = (buf == nil or buf == 0) and vim.api.nvim_get_current_buf() or buf
  local baf = vim.b[buf].autoformat
  if baf ~= nil then return baf end
  return vim.g.autoformat ~= false
end

-- Switch autoformat globally (which drops the current buffer's override), or for the current buffer only.
---@param enable boolean
---@param buffer_only? boolean
local function set_autoformat(enable, buffer_only)
  if buffer_only then
    vim.b.autoformat = enable
  else
    vim.g.autoformat = enable
    vim.b.autoformat = nil
  end
end

function M.setup()
  local conform = require('conform')
  conform.setup({
    -- Synchronous and not quiet: conform's defaults.
    default_format_opts = { timeout_ms = 3000, lsp_format = 'fallback' },
    -- A missing formatter fails quietly (ADR-0002; :checkhealth config lists it). Formatter failures still notify.
    notify_no_formatters = false,
    formatters_by_ft = {},
    formatters = {
      injected = { options = { ignore_errors = true } },
    },
    format_on_save = function(buf)
      if autoformat(buf) then return {} end
    end,
  })

  -- gq formats with conform too (falling back to the built-in formatting when no formatter applies).
  vim.o.formatexpr = "v:lua.require'conform'.formatexpr()"

  local map = vim.keymap.set
  map({ 'n', 'x' }, '<leader>cf', function() conform.format() end, { desc = 'Format' })
  map(
    { 'n', 'x' },
    '<leader>cF',
    function() conform.format({ formatters = { 'injected' } }) end,
    { desc = 'Format Injected Langs' }
  )

  local toggle = require('snacks.toggle')
  toggle({
    name = 'Auto Format (Global)',
    get = function() return vim.g.autoformat ~= false end,
    set = function(state) set_autoformat(state) end,
  }):map('<leader>uf')
  toggle({
    name = 'Auto Format (Buffer)',
    get = function() return autoformat() end,
    set = function(state) set_autoformat(state, true) end,
  }):map('<leader>uF')
end

-- The oxfmt rule: oxfmt by default, the project's own Prettier where the project has a Prettier config and no oxfmt
-- config, and Prettier can format the filetype. In a monorepo the nearer config wins (a package's .prettierrc beats a
-- repo-wide oxfmt config, and the other way round); oxfmt wins a tie. Prettier is a project tool: when it isn't
-- installed in node_modules the file isn't formatted, and a warning says so (never a quiet switch to oxfmt, which
-- would reflow to 100 columns). LSP formatting never stands in on these filetypes.

local oxfmt_configs = { '.oxfmtrc.json', '.oxfmtrc.jsonc', 'oxfmt.config.ts', 'oxfmt.config.mts' }

-- The filetypes Prettier formats with its built-in parsers. Not TOML, for one.
---@type table<string, true>
local prettier_filetypes = {}
-- stylua: ignore
for _, ft in ipairs({
  'javascript', 'javascriptreact', 'typescript', 'typescriptreact', 'vue',
  'json', 'jsonc', 'json5', 'yaml', 'graphql', 'markdown', 'mdx',
  'css', 'scss', 'less', 'html', 'handlebars',
}) do prettier_filetypes[ft] = true end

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

-- The oxfmt rule's conform entry for buf as filetype ft.
---@param buf integer
---@param ft string
---@return conform.FiletypeFormatterInternal
local function oxfmt_rule(buf, ft)
  local name = vim.api.nvim_buf_get_name(buf)
  local dir = name ~= '' and vim.fs.dirname(vim.fs.normalize(vim.fs.abspath(name))) or assert(vim.uv.cwd())
  if not prettier_filetypes[ft] then return { 'oxfmt', lsp_format = 'never' } end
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

-- Every formatter the oxfmt rule can choose (for :checkhealth and its test).
---@return string[]
function M.oxfmt_rule_formatters() return { 'oxfmt', 'prettier' } end

-- Each filetype's formatters: fixed conform formatter names, or 'oxfmt_rule' to choose per buffer with the oxfmt
-- rule.
---@type table<string, string[] | 'oxfmt_rule'>
local registered = {}

-- Set the formatters of each filetype (fixed conform formatter names, or 'oxfmt_rule'), replacing any earlier
-- registration. Language features call this, after setup(); nothing else writes conform's formatters_by_ft. LSP
-- formatting never stands in on a registered filetype, not even when its formatter isn't installed.
---@param by_ft table<string, string[] | 'oxfmt_rule'>
function M.register(by_ft)
  local conform = require('conform')
  for ft, formatters in pairs(by_ft) do
    registered[ft] = formatters
    if type(formatters) == 'table' then
      conform.formatters_by_ft[ft] = vim.list_extend({ lsp_format = 'never' }, formatters)
    else
      conform.formatters_by_ft[ft] = function(buf) return oxfmt_rule(buf, ft) end
    end
  end
end

-- Every registration so far, by filetype.
---@return table<string, string[] | 'oxfmt_rule'>
function M.registered() return vim.deepcopy(registered) end

-- The conform entry for buf as filetype ft (default: the buffer's), or nil when ft has no registered formatters.
-- Not called `formatters`, which the Feature list would read as this Feature's formatter Declaration.
---@param buf integer
---@param ft? string
---@return conform.FiletypeFormatterInternal?
function M.formatters_for(buf, ft)
  ft = ft or vim.bo[buf].filetype
  local formatters = registered[ft]
  if type(formatters) == 'table' then return vim.deepcopy(formatters) end
  if formatters then return oxfmt_rule(buf, ft) end
end

return M
