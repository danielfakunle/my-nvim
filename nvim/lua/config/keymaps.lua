-- Core keymaps that need no plugin. See "Keymap port from LazyVim".
-- Plugin-backed maps (pickers, LSP, toggles, git, buffers) live with their feature.

local map = vim.keymap.set

-- Move by display line unless a count is given.
map({ 'n', 'x' }, 'j', "v:count == 0 ? 'gj' : 'j'", { desc = 'Down', expr = true, silent = true })
map({ 'n', 'x' }, '<Down>', "v:count == 0 ? 'gj' : 'j'", { desc = 'Down', expr = true, silent = true })
map({ 'n', 'x' }, 'k', "v:count == 0 ? 'gk' : 'k'", { desc = 'Up', expr = true, silent = true })
map({ 'n', 'x' }, '<Up>', "v:count == 0 ? 'gk' : 'k'", { desc = 'Up', expr = true, silent = true })

-- Windows
map('n', '<C-h>', '<C-w>h', { desc = 'Go to Left Window', remap = true })
map('n', '<C-j>', '<C-w>j', { desc = 'Go to Lower Window', remap = true })
map('n', '<C-k>', '<C-w>k', { desc = 'Go to Upper Window', remap = true })
map('n', '<C-l>', '<C-w>l', { desc = 'Go to Right Window', remap = true })
map('n', '<C-Up>', '<cmd>resize +2<cr>', { desc = 'Increase Window Height' })
map('n', '<C-Down>', '<cmd>resize -2<cr>', { desc = 'Decrease Window Height' })
map('n', '<C-Left>', '<cmd>vertical resize -2<cr>', { desc = 'Decrease Window Width' })
map('n', '<C-Right>', '<cmd>vertical resize +2<cr>', { desc = 'Increase Window Width' })
map('n', '<leader>-', '<C-w>s', { desc = 'Split Window Below', remap = true })
map('n', '<leader>|', '<C-w>v', { desc = 'Split Window Right', remap = true })

-- Move lines
map('n', '<A-j>', "<cmd>execute 'move .+' . v:count1<cr>==", { desc = 'Move Down' })
map('n', '<A-k>', "<cmd>execute 'move .-' . (v:count1 + 1)<cr>==", { desc = 'Move Up' })
map('i', '<A-j>', '<esc><cmd>m .+1<cr>==gi', { desc = 'Move Down' })
map('i', '<A-k>', '<esc><cmd>m .-2<cr>==gi', { desc = 'Move Up' })
map('v', '<A-j>', ":<C-u>execute \"'<,'>move '>+\" . v:count1<cr>gv=gv", { desc = 'Move Down' })
map('v', '<A-k>', ":<C-u>execute \"'<,'>move '<-\" . (v:count1 + 1)<cr>gv=gv", { desc = 'Move Up' })

-- Buffers
map('n', '<S-h>', '<cmd>bprevious<cr>', { desc = 'Prev Buffer' })
map('n', '<S-l>', '<cmd>bnext<cr>', { desc = 'Next Buffer' })
map('n', '<leader>bb', '<cmd>e #<cr>', { desc = 'Switch to Other Buffer' })
map('n', '<leader>`', '<cmd>e #<cr>', { desc = 'Switch to Other Buffer' })
map('n', '<leader>bD', '<cmd>bd<cr>', { desc = 'Delete Buffer and Window' })

map({ 'i', 'n', 's' }, '<Esc>', function()
  vim.cmd('nohlsearch')
  if vim.snippet.active() then vim.snippet.stop() end
  return '<Esc>'
end, { expr = true, desc = 'Escape and Clear hlsearch' })
map('n', '<leader>ur', '<cmd>nohlsearch<bar>diffupdate<bar>normal! <C-L><cr>', {
  desc = 'Redraw / Clear hlsearch / Diff Update',
})

-- n always searches forward and N backward, whichever of / or ? started the search.
map('n', 'n', "'Nn'[v:searchforward].'zv'", { expr = true, desc = 'Next Search Result' })
map({ 'x', 'o' }, 'n', "'Nn'[v:searchforward]", { expr = true, desc = 'Next Search Result' })
map('n', 'N', "'nN'[v:searchforward].'zv'", { expr = true, desc = 'Prev Search Result' })
map({ 'x', 'o' }, 'N', "'nN'[v:searchforward]", { expr = true, desc = 'Prev Search Result' })

-- Undo break-points
map('i', ',', ',<c-g>u', { desc = 'Undo Break-point' })
map('i', '.', '.<c-g>u', { desc = 'Undo Break-point' })
map('i', ';', ';<c-g>u', { desc = 'Undo Break-point' })

map({ 'i', 'x', 'n', 's' }, '<C-s>', '<cmd>w<cr><esc>', { desc = 'Save File' })
map('x', '<', '<gv', { desc = 'Indent Left' })
map('x', '>', '>gv', { desc = 'Indent Right' })
map('n', 'gco', 'o<esc>Vcx<esc><cmd>normal gcc<cr>fxa<bs>', { desc = 'Add Comment Below' })
map('n', 'gcO', 'O<esc>Vcx<esc><cmd>normal gcc<cr>fxa<bs>', { desc = 'Add Comment Above' })
map('n', '<leader>K', '<cmd>norm! K<cr>', { desc = 'Keywordprg' })
map('n', '<leader>fn', '<cmd>enew<cr>', { desc = 'New File' })

-- Lists and diagnostics
local function toggle_list(is_open, open, close)
  return function()
    local ok, err = pcall(is_open() and close or open)
    if not ok and err then vim.notify(err, vim.log.levels.ERROR) end
  end
end
map(
  'n',
  '<leader>xl',
  toggle_list(function() return vim.fn.getloclist(0, { winid = 0 }).winid ~= 0 end, vim.cmd.lopen, vim.cmd.lclose),
  { desc = 'Location List' }
)
map(
  'n',
  '<leader>xq',
  toggle_list(function() return vim.fn.getqflist({ winid = 0 }).winid ~= 0 end, vim.cmd.copen, vim.cmd.cclose),
  { desc = 'Quickfix List' }
)
map('n', '<leader>cd', vim.diagnostic.open_float, { desc = 'Line Diagnostics' })

map('n', '<leader>qq', '<cmd>qa<cr>', { desc = 'Quit All' })

-- Tabs
map('n', '<leader><tab>l', '<cmd>tablast<cr>', { desc = 'Last Tab' })
map('n', '<leader><tab>o', '<cmd>tabonly<cr>', { desc = 'Close Other Tabs' })
map('n', '<leader><tab>f', '<cmd>tabfirst<cr>', { desc = 'First Tab' })
map('n', '<leader><tab><tab>', '<cmd>tabnew<cr>', { desc = 'New Tab' })
map('n', '<leader><tab>]', '<cmd>tabnext<cr>', { desc = 'Next Tab' })
map('n', '<leader><tab>d', '<cmd>tabclose<cr>', { desc = 'Close Tab' })
map('n', '<leader><tab>[', '<cmd>tabprevious<cr>', { desc = 'Previous Tab' })

-- Inspect
map('n', '<leader>ui', vim.show_pos, { desc = 'Inspect Pos' })
map('n', '<leader>uI', function()
  vim.treesitter.inspect_tree()
  vim.api.nvim_input('I')
end, { desc = 'Inspect Tree' })
