-- Isolated XDG tree for tests and `make install_pack` (built by that target): plugins, state and the
-- lockfile never touch the real ~/.local or ~/.config. Child processes inherit the env vars.
local xdg = vim.fn.getcwd() .. '/deps/xdg'
for _, kind in ipairs({ 'config', 'data', 'state', 'cache' }) do
  vim.env['XDG_' .. kind:upper() .. '_HOME'] = xdg .. '/' .. kind
end

-- --clean drops these from the paths even though stdpath() follows $XDG_*. data/site holds treesitter parsers.
vim.opt.runtimepath:prepend(vim.fn.stdpath('data') .. '/site')
vim.opt.runtimepath:prepend(vim.fn.stdpath('config'))
vim.opt.packpath:prepend(vim.fn.stdpath('data') .. '/site')
