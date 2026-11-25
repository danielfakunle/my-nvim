-- Prints a plugin's revision from the lockfile: `nvim --clean --headless -l scripts/locked_rev.lua <name>`.
local locked = vim.json.decode(table.concat(vim.fn.readfile('nvim/nvim-pack-lock.json'), '\n')).plugins
local entry = assert(locked[_G.arg[1]], 'not in the lockfile: ' .. tostring(_G.arg[1]))
io.write(entry.rev)
