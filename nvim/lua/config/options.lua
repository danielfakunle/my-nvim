-- Options that differ from Neovim 0.12's defaults. See "Options and autocmds port from LazyVim".

vim.g.mapleader = ' '
vim.g.maplocalleader = '\\'
vim.g.markdown_recommended_style = 0

local opt = vim.opt

opt.number = true
opt.relativenumber = true
opt.mouse = 'a'
-- Over SSH the system clipboard is usually unreachable; keep yanks in Neovim's registers there.
opt.clipboard = vim.env.SSH_CONNECTION and '' or 'unnamedplus'
opt.ignorecase = true
opt.smartcase = true

opt.expandtab = true
opt.shiftwidth = 2
opt.tabstop = 2
opt.shiftround = true
opt.smartindent = true

opt.signcolumn = 'yes'
opt.cursorline = true
opt.list = true
opt.wrap = false -- prose filetypes turn it back on (autocmds: wrap_spell)
opt.linebreak = true
opt.smoothscroll = true
opt.scrolloff = 4
opt.sidescrolloff = 8

opt.splitright = true
opt.splitbelow = true
opt.splitkeep = 'screen'
opt.winminwidth = 5
opt.winborder = 'rounded'

-- mini.statusline shows mode and position.
opt.laststatus = 3
opt.showmode = false
opt.ruler = false

opt.undofile = true
opt.undolevels = 10000
opt.updatetime = 200
opt.confirm = true
-- 0.12's defaults without blank and terminal (no empty windows or terminals in sessions), plus skiprtp (vim.pack
-- owns 'runtimepath', not the session).
opt.sessionoptions = { 'buffers', 'curdir', 'folds', 'help', 'skiprtp', 'tabpages', 'winsize' }
opt.virtualedit = 'block'
opt.jumpoptions:append('view') -- keeps 0.12's clean
opt.pumheight = 10
opt.wildmode = 'longest:full,full'
opt.shortmess:append({ W = true, I = true, c = true })
-- Respect .gitignore (0.12's rg default adds -uu). Without rg, 0.12's grep default stays.
if vim.fn.executable('rg') == 1 then opt.grepprg = 'rg --vimgrep' end

-- Indent folds are the fallback where treesitter folds don't apply.
opt.foldmethod = 'indent'
opt.foldlevel = 99
opt.foldtext = ''
opt.fillchars = { diff = '╱', eob = ' ', fold = ' ', foldsep = ' ' }
