local expect = MiniTest.expect
local helpers = require('tests.helpers')
local child = helpers.new_config_neovim()
-- Sources the config in a real startup's order: filetype detection is turned on after init.lua.
local startup = helpers.new_clean_neovim()

before_each(function() child.setup() end)

teardown(function()
  child.stop()
  startup.stop()
end)

-- Temp dirs a test made, deleted after it even when an assertion fails.
local temp_dirs = {}

local function temp_dir()
  local dir = vim.fn.tempname()
  table.insert(temp_dirs, dir)
  return dir
end

after_each(function()
  for _, dir in ipairs(temp_dirs) do
    vim.fn.delete(dir, 'rf')
  end
  temp_dirs = {}
end)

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
    expect.equality(events('checktime'), { 'TermClose', 'TermLeave' })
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

  it('closes a help-like buffer with q, even in the last window', function()
    child.cmd('help | only')
    local help = child.api.nvim_get_current_buf()
    child.lua_get("vim.wait(1000, function() return vim.fn.maparg('q', 'n') ~= '' end)")
    child.type_keys('q')
    expect.equality(child.api.nvim_buf_is_valid(help), false)
    expect.equality(#child.api.nvim_list_wins(), 1)
  end)

  it('equalizes the splits in every tab on resize, keeping the previous tab', function()
    child.cmd('vsplit | vertical resize 10 | tabnew | vsplit | vertical resize 10 | tabnew | tabnext 2 | tabnext 1')
    expect.equality({ child.fn.tabpagenr(), child.fn.tabpagenr('#') }, { 1, 2 })
    child.api.nvim_exec_autocmds('VimResized', {})
    expect.equality({ child.fn.tabpagenr(), child.fn.tabpagenr('#') }, { 1, 2 })
    for _, tab in ipairs(child.api.nvim_list_tabpages()) do
      local wins = child.api.nvim_tabpage_list_wins(tab)
      if #wins == 2 then
        local a, b = child.api.nvim_win_get_width(wins[1]), child.api.nvim_win_get_width(wins[2])
        expect.equality(math.abs(a - b) <= 1, true)
      end
    end
  end)

  it('creates missing parent directories on write', function()
    local file = temp_dir() .. '/a/b/file.txt'
    child.cmd('edit ' .. file)
    child.cmd('write')
    expect.equality(vim.fn.filereadable(file), 1)
  end)
end)

describe('last position', function()
  before_each(function()
    startup.setup()
    startup.cmd('filetype off')
    startup.cmd('luafile nvim/init.lua')
    startup.cmd('filetype plugin indent on')
  end)

  -- The line a file named name opens on again, after leaving it on line 4.
  local function reopened_line(name)
    local dir = temp_dir()
    vim.fn.mkdir(dir, 'p')
    local file = dir .. '/' .. name
    vim.fn.writefile({ '1', '2', '3', '4', '5' }, file)
    startup.cmd('edit ' .. file)
    startup.api.nvim_win_set_cursor(0, { 4, 0 })
    startup.cmd('enew | bdelete #')
    startup.cmd('edit ' .. file)
    return startup.fn.line('.')
  end

  it('is restored', function() expect.equality(reopened_line('notes.txt'), 4) end)

  it('is skipped for a commit message', function() expect.equality(reopened_line('COMMIT_EDITMSG'), 1) end)
end)
