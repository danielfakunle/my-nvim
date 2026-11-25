-- Formatting: conform formats on save (synchronously, under the vim.g/vim.b.autoformat switches), on <leader>cf and
-- through gq. See "Formatter and linter per language". Every filetype's formatter belongs to its language feature,
-- which adds it to require('conform').formatters_by_ft. Filetypes without one use an attached LSP's formatting.

vim.pack.add({ 'https://github.com/stevearc/conform.nvim' }, { confirm = false })

local conform = require('conform')
local format = require('util.format')
local toggle = require('snacks.toggle')

conform.setup({
  -- Synchronous and not quiet: conform's defaults.
  default_format_opts = { timeout_ms = 3000, lsp_format = 'fallback' },
  formatters_by_ft = {},
  formatters = {
    injected = { options = { ignore_errors = true } },
  },
  format_on_save = function(buf)
    if format.enabled(buf) then return {} end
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

toggle({
  name = 'Auto Format (Global)',
  get = function() return vim.g.autoformat ~= false end,
  set = function(state) format.enable(state) end,
}):map('<leader>uf')
toggle({
  name = 'Auto Format (Buffer)',
  get = function() return format.enabled() end,
  set = function(state) format.enable(state, true) end,
}):map('<leader>uF')
