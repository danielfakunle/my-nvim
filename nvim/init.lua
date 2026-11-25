-- Neovim 0.12's experimental messages and cmdline UI (ui2), first so it presents every startup message.
require('vim._core.ui2').enable()

-- Order matters: leader keys (options) before keymaps, PackChanged hooks before the first vim.pack.add (pack).
require('config.options')
require('config.pack')
require('config.keymaps')
require('plugins.snacks_core')
require('config.autocmds')

require('plugins.editing')
require('plugins.treesitter')
require('plugins.textobjects')
require('plugins.ui')
require('plugins.git')
require('plugins.comments')
require('plugins.lsp')
require('plugins.completion')
require('plugins.formatting')
require('plugins.sidekick')
require('plugins.sessions')

-- Language features, after LSP core and formatting (they enable servers and add conform formatters).
require('plugins.lang.python')
require('plugins.lang.shell')
require('plugins.lang.typescript')
require('plugins.lang.json')
require('plugins.lang.yaml')
require('plugins.lang.toml')
require('plugins.lang.web')
require('plugins.lang.markdown')
require('plugins.lang.lua')

-- Neovim's built-in catppuccin: Latte when 'background' is light, Mocha when dark.
vim.cmd.colorscheme('catppuccin')
