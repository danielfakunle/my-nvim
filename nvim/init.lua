-- Neovim 0.12's experimental messages and cmdline UI (ui2), first so it presents every startup message.
require('vim._core.ui2').enable()

-- Order matters: leader keys (options) before keymaps, and every plugin on the runtimepath (pack) before any Feature.
require('config.options')
require('config.pack')
require('config.keymaps')
require('config.autocmds')

-- Every Feature, in order (config/features.lua).
require('config.features').setup()

-- The catppuccin plugin: Latte when 'background' is light, Mocha when dark, with the terminal's background showing
-- through. 'catppuccin-nvim' is the plugin's own name for it; plain 'catppuccin' is also Neovim's built-in.
require('catppuccin').setup({
  transparent_background = true,
  float = {
    transparent = true,
  },
})
vim.cmd.colorscheme('catppuccin-nvim')
