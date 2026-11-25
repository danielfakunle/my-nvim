local expect = MiniTest.expect
local child = require('tests.helpers').new_config_neovim()

before_each(function() child.setup() end)

teardown(function() child.stop() end)

local function desc(mode, lhs, buf)
  return child.lua(
    'local lhs, mode, buf = ...; return vim.api.nvim_buf_call(buf, function() return vim.fn.maparg(lhs, mode, false, true).desc end)',
    { lhs, mode, buf or 0 }
  )
end

local function expect_descs(expected, buf)
  for _, m in ipairs(expected) do
    expect.equality({ m[1], m[2], desc(m[1], m[2], buf) }, m)
  end
end

-- A temp directory holding a visible file, a hidden one and a subdirectory with a file in it.
local function make_tree()
  local dir = child.fn.resolve(child.fn.tempname())
  child.fn.mkdir(dir .. '/sub', 'p')
  child.fn.writefile({}, dir .. '/visible')
  child.fn.writefile({}, dir .. '/.hidden')
  child.fn.writefile({}, dir .. '/sub/file')
  return dir
end

local function explorer_dir() return child.lua('return MiniFiles.get_explorer_state().branch[1]') end
local function shows_hidden()
  local text = table.concat(child.api.nvim_buf_get_lines(0, 0, -1, false), '\n')
  return text:find('.hidden', 1, true) ~= nil
end

describe('surround', function()
  it(
    'maps gs*',
    function()
      expect_descs({
        { 'n', 'gsa', 'Add surrounding' },
        { 'x', 'gsa', 'Add surrounding to selection' },
        { 'n', 'gsd', 'Delete surrounding' },
        { 'n', 'gsr', 'Replace surrounding' },
        { 'n', 'gsf', 'Find right surrounding' },
        { 'n', 'gsF', 'Find left surrounding' },
        { 'n', 'gsh', 'Highlight surrounding' },
        { 'n', 'gsn', 'Update Surround n_lines' },
      })
    end
  )
end)

describe('bracketed', function()
  it(
    'maps the bracket targets',
    function()
      expect_descs({
        { 'n', ']b', 'Buffer forward' },
        { 'n', '[d', 'Diagnostic backward' },
        { 'n', ']w', 'Window forward' },
        { 'n', '[t', 'Treesitter backward' },
        { 'n', ']e', 'Next Error' },
        { 'n', '[e', 'Prev Error' },
      })
    end
  )

  it('leaves [c and ]c to diff hunks', function()
    expect.equality(child.fn.maparg(']c', 'n'), '')
    expect.equality(child.fn.maparg('[c', 'n'), '')
  end)

  it('jumps over warnings to errors with ]e and [e', function()
    child.api.nvim_buf_set_lines(0, 0, -1, false, { 'a', 'b', 'c', 'd' })
    child.lua([[
      local ns = vim.api.nvim_create_namespace('test_editing')
      local S = vim.diagnostic.severity
      vim.diagnostic.set(ns, 0, {
        { lnum = 1, col = 0, message = 'warn', severity = S.WARN },
        { lnum = 2, col = 0, message = 'error', severity = S.ERROR },
      })
    ]])
    child.type_keys(']e')
    expect.equality(child.fn.line('.'), 3)
    child.type_keys('G', '[e')
    expect.equality(child.fn.line('.'), 3)
  end)
end)

describe('pairs', function()
  it('maps the pairs in insert and command mode only', function()
    for _, mode in ipairs({ 'i', 'c' }) do
      expect.equality({ mode, child.fn.maparg('(', mode, false, true).desc }, { mode, 'Open action for "()" pair' })
    end
    expect.equality(child.fn.maparg('(', 't'), '')
  end)

  it('closes a bracket in insert and command mode', function()
    child.type_keys('i', 'f(', '<Esc>')
    expect.equality(child.api.nvim_get_current_line(), 'f()')
    child.type_keys(':', 'let g:x = [', '<CR>')
    expect.equality(child.g.x, {})
  end)
end)

describe('files', function()
  it(
    'maps the explorer keys',
    function()
      expect_descs({
        { 'n', '<Space>e', 'Explorer (Directory of Current File)' },
        { 'n', '<Space>E', 'Explorer (cwd)' },
      })
    end
  )

  it('opens at the current file with <leader>e, or the cwd without one', function()
    local dir = make_tree()
    child.type_keys(' e')
    expect.equality(explorer_dir(), child.fn.getcwd())
    child.lua('MiniFiles.close()')

    child.cmd('edit ' .. dir .. '/sub/file')
    child.type_keys(' e')
    expect.equality(explorer_dir(), dir .. '/sub')
  end)

  it('opens at the cwd with <leader>E', function()
    local dir = make_tree()
    child.fn.chdir(dir)
    child.cmd('edit ' .. dir .. '/sub/file')
    child.type_keys(' E')
    expect.equality(explorer_dir(), dir)
  end)

  it('maps the in-explorer keys', function()
    child.type_keys(' E')
    expect_descs({
      { 'n', '<Right>', 'Go in entry' },
      { 'n', '<CR>', 'Go in entry plus' },
      { 'n', '<Left>', 'Go out of directory' },
      { 'n', '<BS>', 'Go out of directory plus' },
      { 'n', '_', 'Reset' },
      { 'n', 'g.', 'Toggle hidden files' },
      { 'n', 'gc', 'Set cwd' },
      { 'n', '<C-W>s', 'Open in horizontal split' },
      { 'n', '<C-W>v', 'Open in vertical split' },
      { 'n', '<C-W>S', 'Open in horizontal split and close' },
      { 'n', '<C-W>V', 'Open in vertical split and close' },
    }, child.api.nvim_get_current_buf())
  end)

  it('toggles hidden files with g.', function()
    local dir = make_tree()
    child.fn.chdir(dir)
    child.type_keys(' E')
    expect.equality(shows_hidden(), true)
    child.type_keys('g.')
    expect.equality(shows_hidden(), false)
    child.type_keys('g.')
    expect.equality(shows_hidden(), true)
  end)

  it('keeps hidden files hidden in the next explorer', function()
    local dir = make_tree()
    child.fn.chdir(dir)
    child.type_keys(' E', 'g.')
    child.lua('MiniFiles.close()')
    child.lua('MiniFiles.open(..., false)', { dir })
    expect.equality(shows_hidden(), false)
  end)

  it('sets the cwd to the directory of the entry with gc', function()
    local dir = make_tree()
    child.cmd('edit ' .. dir .. '/sub/file')
    -- gc shares a prefix with the global gcc/gco/gcO, so it fires after 'timeoutlen'.
    child.o.timeoutlen = 10
    child.type_keys(' e', 'gc')
    -- Poll: the child is blocked (no RPC) until 'timeoutlen' resolves the mapping.
    local set = vim.wait(
      2000,
      function() return not child.api.nvim_get_mode().blocking and child.fn.getcwd() == dir .. '/sub' end,
      10
    )
    expect.equality({ set, child.fn.getcwd() }, { true, dir .. '/sub' })
  end)

  it('opens the entry in a split with <C-w>v', function()
    local dir = make_tree()
    child.cmd('edit ' .. dir .. '/sub/file')
    child.type_keys(' e', '<C-w>v')
    child.lua('MiniFiles.close()')
    expect.equality(#child.api.nvim_tabpage_list_wins(0), 2)
    expect.equality(child.api.nvim_buf_get_name(0), dir .. '/sub/file')
  end)
end)
