-- The test runner (`make test`, `make test_file`): a test child's startup plus mini.test, which children never load.
dofile('scripts/minimal_init.lua')
vim.opt.runtimepath:append('deps/mini.nvim')

-- The lockfile before any test child sources the config, for test_startup's "leaves the lockfile unchanged".
vim.g.lockfile_at_start = vim.fn.readfile('nvim/nvim-pack-lock.json')

require('mini.test').setup({
  collect = {
    find_files = function() return vim.fn.globpath('tests', '**/test_*.lua', true, true) end,
  },
})
