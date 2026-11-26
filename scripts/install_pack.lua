-- Fills deps/xdg from the committed lockfile. Run by `make install_pack`; needs the network.
dofile('scripts/env.lua')

-- Sourcing the config installs missing plugins at their locked revisions and fires PackChanged hooks.
vim.cmd.luafile('nvim/init.lua')
-- Plugins already on disk are never checked by vim.pack.add(); bring them back to the lockfile.
vim.pack.update(nil, { target = 'lockfile', force = true })

-- The config's parser install is async and `-l` exits when this script ends, so wait for it here.
-- update() then rebuilds any parser whose revision the (possibly just synced) plugin pins differently.
local ts = require('nvim-treesitter')
local parsers =
  vim.list_extend(vim.deepcopy(require('plugins.treesitter').parsers), require('config.features').parsers())
assert(ts.install(parsers):wait(10 * 60 * 1000), 'treesitter: a parser failed to install')
assert(ts.update():wait(10 * 60 * 1000), 'treesitter: a parser failed to update')

-- blink.cmp fetches its prebuilt fuzzy binary on setup(), asynchronously. Let that first check finish (it
-- ends in completion.setup()), then check again for the revision the lockfile sync left on disk, so the
-- binary always matches it and tests never download.
local timeout = 5 * 60 * 1000
assert(
  vim.wait(timeout, function() return package.loaded['blink.cmp.completion'] ~= nil end),
  'blink.cmp: setup never finished'
)
local fuzzy ---@type string?
require('blink.cmp.fuzzy.download').ensure_downloaded(function(err, implementation)
  assert(not err, err)
  fuzzy = implementation
end)
assert(vim.wait(timeout, function() return fuzzy ~= nil end), 'blink.cmp: fuzzy binary check timed out')
assert(fuzzy == 'rust', 'blink.cmp: no prebuilt fuzzy binary, fell back to ' .. tostring(fuzzy))
