-- snacks.nvim: picker (also vim.ui.select), input (vim.ui.input), bigfile, bufdelete, words, rename, terminal.
-- Keymaps from "Keymap port from LazyVim"; "root" variants use util.root (LSP root → .git → cwd).

vim.pack.add({ 'https://github.com/folke/snacks.nvim' }, { confirm = false })

local Snacks = require('snacks')
local root = require('util.root')

-- In a split terminal, <C-h/j/k/l> leave for the neighbouring window. A floating one gets the key.
local function term_nav(dir)
  ---@param self { is_floating: fun(self): boolean } A snacks.terminal
  return function(self)
    return self:is_floating() and '<c-' .. dir .. '>' or vim.schedule(function() vim.cmd.wincmd(dir) end)
  end
end

Snacks.setup({
  bigfile = { enabled = true },
  input = { enabled = true },
  picker = { enabled = true },
  words = { enabled = true },
  terminal = {
    win = {
      keys = {
        nav_h = { '<C-h>', term_nav('h'), desc = 'Go to Left Window', expr = true, mode = 't' },
        nav_j = { '<C-j>', term_nav('j'), desc = 'Go to Lower Window', expr = true, mode = 't' },
        nav_k = { '<C-k>', term_nav('k'), desc = 'Go to Upper Window', expr = true, mode = 't' },
        nav_l = { '<C-l>', term_nav('l'), desc = 'Go to Right Window', expr = true, mode = 't' },
        hide_slash = { '<C-/>', 'hide', desc = 'Hide Terminal', mode = 't' },
        hide_underscore = { '<C-_>', 'hide', desc = 'Hide Terminal', mode = 't' },
      },
    },
  },
})

local map = vim.keymap.set
local picker = Snacks.picker

-- A picker source opened at root() of the buffer at keypress time.
local function at_root(source, opts)
  return function() picker.pick(source, vim.tbl_extend('force', { cwd = root() }, opts or {})) end
end

-- Pickers
map('n', '<leader><space>', at_root('files'), { desc = 'Find Files (Root Dir)' })
map('n', '<leader>ff', at_root('files'), { desc = 'Find Files (Root Dir)' })
map('n', '<leader>fF', function() picker.files() end, { desc = 'Find Files (cwd)' })
map('n', '<leader>/', at_root('grep'), { desc = 'Grep (Root Dir)' })
map('n', '<leader>sg', at_root('grep'), { desc = 'Grep (Root Dir)' })
map('n', '<leader>sG', function() picker.grep() end, { desc = 'Grep (cwd)' })
map({ 'n', 'x' }, '<leader>sw', at_root('grep_word'), { desc = 'Visual selection or word (Root Dir)' })
map({ 'n', 'x' }, '<leader>sW', function() picker.grep_word() end, { desc = 'Visual selection or word (cwd)' })
map('n', '<leader>fr', function() picker.recent({ filter = { cwd = root() } }) end, { desc = 'Recent (Root Dir)' })
map('n', '<leader>fR', function() picker.recent({ filter = { cwd = true } }) end, { desc = 'Recent (cwd)' })
map('n', '<leader>,', function() picker.buffers() end, { desc = 'Buffers' })
map('n', '<leader>fb', function() picker.buffers() end, { desc = 'Buffers' })
map('n', '<leader>fB', function() picker.buffers({ hidden = true, nofile = true }) end, { desc = 'Buffers (all)' })
map('n', '<leader>:', function() picker.command_history() end, { desc = 'Command History' })
map('n', '<leader>sc', function() picker.command_history() end, { desc = 'Command History' })
map('n', '<leader>fc', function() picker.files({ cwd = vim.fn.stdpath('config') }) end, { desc = 'Find Config File' })
map('n', '<leader>fg', function() picker.git_files() end, { desc = 'Find Files (git-files)' })
map('n', '<leader>sb', function() picker.lines() end, { desc = 'Buffer Lines' })
map('n', '<leader>sB', function() picker.grep_buffers() end, { desc = 'Grep Open Buffers' })
map('n', '<leader>s"', function() picker.registers() end, { desc = 'Registers' })
map('n', '<leader>s/', function() picker.search_history() end, { desc = 'Search History' })
map('n', '<leader>sa', function() picker.autocmds() end, { desc = 'Autocmds' })
map('n', '<leader>sC', function() picker.commands() end, { desc = 'Commands' })
map('n', '<leader>sd', function() picker.diagnostics() end, { desc = 'Diagnostics' })
map('n', '<leader>sD', function() picker.diagnostics_buffer() end, { desc = 'Buffer Diagnostics' })
map('n', '<leader>sh', function() picker.help() end, { desc = 'Help Pages' })
map('n', '<leader>sH', function() picker.highlights() end, { desc = 'Highlights' })
map('n', '<leader>si', function() picker.icons() end, { desc = 'Icons' })
map('n', '<leader>sj', function() picker.jumps() end, { desc = 'Jumps' })
map('n', '<leader>sk', function() picker.keymaps() end, { desc = 'Keymaps' })
map('n', '<leader>sl', function() picker.loclist() end, { desc = 'Location List' })
map('n', '<leader>sm', function() picker.marks() end, { desc = 'Marks' })
map('n', '<leader>sM', function() picker.man() end, { desc = 'Man Pages' })
map('n', '<leader>sq', function() picker.qflist() end, { desc = 'Quickfix List' })
map('n', '<leader>sR', function() picker.resume() end, { desc = 'Resume' })
map('n', '<leader>su', function() picker.undo() end, { desc = 'Undotree' })
map('n', '<leader>uC', function() picker.colorschemes() end, { desc = 'Colorschemes' })

-- Buffers (<leader>bb, <leader>` and <leader>bD are core keymaps)
map('n', '<leader>bd', function() Snacks.bufdelete() end, { desc = 'Delete Buffer' })
map('n', '<leader>bo', function() Snacks.bufdelete.other() end, { desc = 'Delete Other Buffers' })
map('n', '<leader>bi', function() Snacks.bufdelete.invisible() end, { desc = 'Delete Invisible Buffers' })

-- Words: jump between LSP references to the word under the cursor
map('n', ']]', function() Snacks.words.jump(vim.v.count1) end, { desc = 'Next Reference' })
map('n', '[[', function() Snacks.words.jump(-vim.v.count1) end, { desc = 'Prev Reference' })
map('n', '<a-n>', function() Snacks.words.jump(vim.v.count1, true) end, { desc = 'Next Reference' })
map('n', '<a-p>', function() Snacks.words.jump(-vim.v.count1, true) end, { desc = 'Prev Reference' })

-- Terminal. <C-_> is what many terminals send for <C-/>.
map('n', '<leader>ft', function() Snacks.terminal(nil, { cwd = root() }) end, { desc = 'Terminal (Root Dir)' })
map('n', '<leader>fT', function() Snacks.terminal() end, { desc = 'Terminal (cwd)' })
local function focus_root() Snacks.terminal.focus(nil, { cwd = root() }) end
map({ 'n', 't' }, '<C-/>', focus_root, { desc = 'Terminal (Root Dir)' })
map({ 'n', 't' }, '<C-_>', focus_root, { desc = 'Terminal (Root Dir)' })

-- Rename: renames and moves in the mini.files explorer tell LSP servers (willRenameFiles/didRenameFiles).
vim.api.nvim_create_autocmd('User', {
  group = vim.api.nvim_create_augroup('config_snacks_rename', { clear = true }),
  pattern = 'MiniFilesActionRename',
  callback = function(ev) Snacks.rename.on_rename_file(ev.data.from, ev.data.to) end,
})
