-- Run before every test run (`make test`, `make test_file`). Tests stay offline, so everything `make install` puts in
-- deps/ must already be there: plugins at their locked revisions, blink's fuzzy binary, every listed parser and
-- the test runner. Exits 1 listing what's missing, instead of a test run downloading it.
dofile('scripts/env.lua')

local missing = {} ---@type string[]
local function check(ok, what)
  if not ok then table.insert(missing, what) end
end

---@param dir string
---@return string?
local function head(dir)
  local result = vim.system({ 'git', '-C', dir, 'rev-parse', 'HEAD' }, { text = true }):wait()
  return result.code == 0 and vim.trim(result.stdout) or nil
end

local locked = vim.json.decode(table.concat(vim.fn.readfile('nvim/nvim-pack-lock.json'), '\n')).plugins
local opt = vim.fn.stdpath('data') .. '/site/pack/core/opt/'
for name, entry in pairs(locked) do
  check(head(opt .. name) == entry.rev, ('plugin %s at %s'):format(name, entry.rev))
end
check(head('deps/mini.nvim') == locked['mini.nvim'].rev, 'deps/mini.nvim (the test runner) at the locked revision')
check(#vim.fn.glob(opt .. 'blink.cmp/target/release/libblink_cmp_fuzzy.*', true, true) > 0, 'blink.cmp fuzzy binary')

-- The parser list: the treesitter module's (without its install on load), then every Feature's.
package.loaded['nvim-treesitter'] = { install = function() end }
local parsers = dofile('nvim/lua/plugins/treesitter.lua').parsers
vim.list_extend(parsers, require('config.features').parsers())
for _, lang in ipairs(parsers) do
  check(vim.uv.fs_stat(vim.fn.stdpath('data') .. '/site/parser/' .. lang .. '.so') ~= nil, 'parser ' .. lang)
end

if #missing > 0 then
  io.stderr:write("deps/ is incomplete, run 'make install':\n  " .. table.concat(missing, '\n  ') .. '\n')
  os.exit(1)
end
