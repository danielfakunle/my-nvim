-- Fills deps/xdg from the committed lockfile. Run by `make install_pack`; needs the network.
dofile('scripts/env.lua')

-- Sourcing the config installs missing plugins at their locked revisions and fires PackChanged hooks.
vim.cmd.luafile('nvim/init.lua')
-- Plugins already on disk are never checked by vim.pack.add(); bring them back to the lockfile.
vim.pack.update(nil, { target = 'lockfile', force = true })

-- The config's parser install is async and `-l` exits when this script ends, so wait for it here.
-- update() then rebuilds any parser whose revision the (possibly just synced) plugin pins differently.
local ts = require('nvim-treesitter')
ts.install(require('plugins.treesitter').parsers):wait(10 * 60 * 1000)
ts.update():wait(10 * 60 * 1000)
