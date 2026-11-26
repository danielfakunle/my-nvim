-- Neovim 0.12's experimental messages and cmdline UI (ui2), first so it presents every startup message.
require('vim._core.ui2').enable()

-- Order matters: leader keys (options) before keymaps, and every plugin on the runtimepath (pack) before any Feature.
require('config.options')
require('config.pack')
require('config.keymaps')
require('config.autocmds')

-- Every Feature, in order (config/features.lua).
require('config.features').setup()

-- Neovim's built-in catppuccin: Latte when 'background' is light, Mocha when dark.
vim.cmd.colorscheme('catppuccin')
