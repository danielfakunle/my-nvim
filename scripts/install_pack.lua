-- Fills deps/xdg from the committed lockfile. Run by `make install_pack`; needs the network.
dofile('scripts/env.lua')

-- Sourcing the config installs missing plugins at their locked revisions and fires PackChanged hooks.
vim.cmd.luafile('nvim/init.lua')
-- Plugins already on disk are never checked by vim.pack.add(); bring them back to the lockfile.
vim.pack.update(nil, { target = 'lockfile', force = true })
