local expect = MiniTest.expect
local child = require('tests.helpers').new_config_neovim()

before_each(function() child.setup() end)

teardown(function() child.stop() end)

local function events(group)
  local found = {}
  for _, au in ipairs(child.api.nvim_get_autocmds({ group = 'config_' .. group })) do
    found[au.event] = true
  end
  local list = vim.tbl_keys(found)
  table.sort(list)
  return list
end

describe('autocmds', function()
  it('registers each group on its events', function()
    expect.equality(events('checktime'), { 'FocusGained', 'TermClose', 'TermLeave' })
    expect.equality(events('highlight_yank'), { 'TextYankPost' })
    expect.equality(events('resize_splits'), { 'VimResized' })
    expect.equality(events('last_loc'), { 'BufReadPost' })
    expect.equality(events('close_with_q'), { 'FileType' })
    expect.equality(events('man_unlisted'), { 'FileType' })
    expect.equality(events('wrap_spell'), { 'FileType' })
    expect.equality(events('auto_create_dir'), { 'BufWritePre' })
  end)

  it('wraps and spell-checks prose', function()
    child.bo.filetype = 'text' -- not markdown, whose server would start
    expect.equality(child.wo.wrap, true)
    expect.equality(child.wo.spell, true)
  end)

  it('maps q in help-like buffers', function()
    child.bo.filetype = 'qf'
    child.lua_get("vim.wait(1000, function() return vim.fn.maparg('q', 'n') ~= '' end)") -- the keymap is scheduled
    expect.equality(child.bo.buflisted, false)
    expect.equality(child.lua_get("vim.fn.maparg('q', 'n', false, true).desc"), 'Quit buffer')
  end)

  it('creates missing parent directories on write', function()
    local dir = vim.fn.tempname()
    local file = dir .. '/a/b/file.txt'
    child.cmd('edit ' .. file)
    child.cmd('write')
    expect.equality(vim.fn.filereadable(file), 1)
    vim.fn.delete(dir, 'rf')
  end)
end)
