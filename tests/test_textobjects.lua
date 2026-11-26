local expect = MiniTest.expect
local child = require('tests.helpers').new_config_neovim()

before_each(function() child.setup() end)

teardown(function() child.stop() end)

local function desc(mode, lhs)
  return child.lua('local lhs, mode = ...; return vim.fn.maparg(lhs, mode, false, true).desc', { lhs, mode })
end

-- Two bash functions: bash has a `textobjects` query, and (unlike lua or python) no language server starts.
local script = { 'foo() {', '  echo "$1"', '}', '', 'bar() {', '  echo 2', '}' }

local function edit_script()
  child.api.nvim_buf_set_lines(0, 0, -1, false, script)
  child.bo.filetype = 'bash'
end

-- Diffs the current buffer against a scratch copy with line `lnum` changed to `text`, back in the original window.
local function diff_against_copy(lnum, text)
  local copy = child.api.nvim_buf_get_lines(0, 0, -1, false)
  copy[lnum] = text
  child.cmd('vnew')
  child.api.nvim_buf_set_lines(0, 0, -1, false, copy)
  child.cmd('diffthis | wincmd p | diffthis')
end

-- Visual, not a yank or delete: 'clipboard' is unnamedplus, and a test must not touch the real clipboard.
local function selected_lines(keys)
  child.type_keys(keys, '<Esc>')
  return { child.fn.line("'<"), child.fn.line("'>") }
end

describe('mini.ai', function()
  it('adds the custom textobjects', function()
    local objects = child.lua_get('vim.tbl_keys(MiniAi.config.custom_textobjects)')
    table.sort(objects)
    expect.equality(objects, { 'U', 'c', 'd', 'e', 'f', 'g', 'o', 't', 'u' })
    expect.equality(child.lua_get('MiniAi.config.n_lines'), 500)
  end)

  it('leaves 0.12 an and in to node selection', function()
    expect.equality(desc('x', 'an'), 'Select parent (outer) node')
    expect.equality(desc('x', 'in'), 'Select child (inner) node')
    expect.equality(child.fn.maparg('al', 'x'), '')
    expect.equality(child.fn.maparg('il', 'x'), '')
  end)

  it('selects a function from the treesitter query with af', function()
    edit_script()
    child.type_keys('6G')
    expect.equality(selected_lines('vaf'), { 5, 7 })
  end)

  it('selects the buffer with ag', function()
    edit_script()
    child.type_keys('4G')
    expect.equality(selected_lines('vag'), { 1, 7 })
  end)
end)

describe('treesitter moves', function()
  it('maps the moves where the filetype has a textobjects query', function()
    edit_script()
    for _, m in ipairs({
      { ']f', 'Next Function Start' },
      { ']F', 'Next Function End' },
      { '[f', 'Prev Function Start' },
      { '[F', 'Prev Function End' },
      { ']c', 'Next Class Start' },
      { ']C', 'Next Class End' },
      { '[c', 'Prev Class Start' },
      { '[C', 'Prev Class End' },
      { ']a', 'Next Parameter Start' },
      { ']A', 'Next Parameter End' },
      { '[a', 'Prev Parameter Start' },
      { '[A', 'Prev Parameter End' },
    }) do
      for _, mode in ipairs({ 'n', 'x', 'o' }) do
        expect.equality({ mode, m[1], desc(mode, m[1]) }, { mode, m[1], m[2] })
      end
    end
  end)

  it('leaves filetypes without a textobjects query alone', function()
    child.bo.filetype = 'text'
    for _, lhs in ipairs({ ']f', '[f', ']c', '[c' }) do
      expect.equality({ lhs, child.fn.maparg(lhs, 'n') }, { lhs, '' })
    end
    -- 0.12's argument-list ]a and [a stay.
    expect.equality(desc('n', ']a'), ':next')
    expect.equality(desc('n', '[a'), ':previous')
  end)

  it('jumps between functions with ]f, [f and ]F', function()
    edit_script()
    child.type_keys('gg', ']f')
    expect.equality(child.fn.line('.'), 5)
    child.type_keys('G', '[f')
    expect.equality(child.fn.line('.'), 5)
    child.type_keys('gg', ']F')
    expect.equality(child.fn.line('.'), 3)
  end)

  it('follows diff hunks with ]c and [c in diff mode', function()
    edit_script()
    diff_against_copy(6, '  echo 3')
    child.type_keys('gg', ']c')
    expect.equality(child.fn.line('.'), 6)
    child.type_keys('G', '[c')
    expect.equality(child.fn.line('.'), 6)
  end)

  it('moves to class ends with ]C and [C in diff mode, leaving ]c to the hunks', function()
    -- Python, for its @class.outer. Its servers start and are refused (see tests/helpers.lua): harmless here.
    -- Each class ends after its method, so class ends (4, 10) differ from function ends (3, 9).
    local classes = {
      'class A:',
      '    def f(self):',
      '        pass',
      '    x = 1',
      '',
      '',
      'class B:',
      '    def g(self):',
      '        pass',
      '    x = 2',
    }
    child.api.nvim_buf_set_lines(0, 0, -1, false, classes)
    child.bo.filetype = 'python'
    diff_against_copy(8, '    def h(self):')
    child.type_keys('gg', ']C')
    expect.equality(child.fn.line('.'), 4)
    child.type_keys(']C')
    expect.equality(child.fn.line('.'), 10)
    child.type_keys('[C')
    expect.equality(child.fn.line('.'), 4)
    -- The hunk (8), not the next class start (7).
    child.type_keys('gg', ']c')
    expect.equality(child.fn.line('.'), 8)
  end)
end)

describe('bracketed', function()
  it('turns the file target off, leaving ]f to the treesitter moves', function()
    expect.equality(child.lua_get('MiniBracketed.config.file.suffix'), '')
    expect.equality(child.fn.maparg(']f', 'n'), '')
    expect.equality(child.fn.maparg('[f', 'n'), '')
  end)
end)
