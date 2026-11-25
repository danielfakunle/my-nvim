local expect = MiniTest.expect
local child = require('tests.helpers').new_config_neovim()

before_each(function() child.setup() end)

teardown(function() child.stop() end)

local function desc(mode, lhs)
  return child.lua('local lhs, mode = ...; return vim.fn.maparg(lhs, mode, false, true).desc', { lhs, mode })
end

-- Replace Snacks functions (by dotted path) with recorders of their arguments, so keymaps open nothing.
local function record(paths)
  child.lua(
    [=[
    _G.calls = {}
    for _, path in ipairs(...) do
      local parts = vim.split(path, '.', { plain = true })
      local t = require('snacks')
      for i = 1, #parts - 1 do t = t[parts[i]] end
      t[parts[#parts]] = function(...) table.insert(_G.calls, { path, ... }) end
    end
  ]=],
    { paths }
  )
end

local function calls() return child.lua_get('_G.calls') end

describe('snacks', function()
  it('enables only the chosen modules', function()
    local enabled = child.lua([[
      local ret = {}
      for _, name in ipairs({ 'bigfile', 'input', 'picker', 'words', 'notifier', 'dashboard', 'indent', 'statuscolumn', 'explorer', 'scroll' }) do
        ret[name] = require('snacks').config[name].enabled == true
      end
      return ret
    ]])
    expect.equality(enabled, {
      bigfile = true,
      input = true,
      picker = true,
      words = true,
      notifier = false,
      dashboard = false,
      indent = false,
      statuscolumn = false,
      explorer = false,
      scroll = false,
    })
  end)

  it('takes over vim.ui.input and vim.ui.select', function()
    -- Both are swapped in on first use, so a fresh child shows Snacks' replacements once a UI call is made.
    expect.equality(child.lua_get('debug.getinfo(vim.ui.input, "S").source:find("snacks") ~= nil'), true)
    expect.equality(child.lua_get('debug.getinfo(vim.ui.select, "S").source:find("snacks") ~= nil'), true)
  end)

  it('maps the picker, buffer and terminal keys', function()
    local expected = {
      { 'n', '<Space><Space>', 'Find Files (Root Dir)' },
      { 'n', '<Space>ff', 'Find Files (Root Dir)' },
      { 'n', '<Space>fF', 'Find Files (cwd)' },
      { 'n', '<Space>/', 'Grep (Root Dir)' },
      { 'n', '<Space>sg', 'Grep (Root Dir)' },
      { 'n', '<Space>sG', 'Grep (cwd)' },
      { 'n', '<Space>sw', 'Visual selection or word (Root Dir)' },
      { 'x', '<Space>sw', 'Visual selection or word (Root Dir)' },
      { 'n', '<Space>sW', 'Visual selection or word (cwd)' },
      { 'x', '<Space>sW', 'Visual selection or word (cwd)' },
      { 'n', '<Space>fr', 'Recent (Root Dir)' },
      { 'n', '<Space>fR', 'Recent (cwd)' },
      { 'n', '<Space>,', 'Buffers' },
      { 'n', '<Space>fb', 'Buffers' },
      { 'n', '<Space>fB', 'Buffers (all)' },
      { 'n', '<Space>:', 'Command History' },
      { 'n', '<Space>sc', 'Command History' },
      { 'n', '<Space>fc', 'Find Config File' },
      { 'n', '<Space>fg', 'Find Files (git-files)' },
      { 'n', '<Space>sb', 'Buffer Lines' },
      { 'n', '<Space>sB', 'Grep Open Buffers' },
      { 'n', '<Space>s"', 'Registers' },
      { 'n', '<Space>s/', 'Search History' },
      { 'n', '<Space>sa', 'Autocmds' },
      { 'n', '<Space>sC', 'Commands' },
      { 'n', '<Space>sd', 'Diagnostics' },
      { 'n', '<Space>sD', 'Buffer Diagnostics' },
      { 'n', '<Space>sh', 'Help Pages' },
      { 'n', '<Space>sH', 'Highlights' },
      { 'n', '<Space>si', 'Icons' },
      { 'n', '<Space>sj', 'Jumps' },
      { 'n', '<Space>sk', 'Keymaps' },
      { 'n', '<Space>sl', 'Location List' },
      { 'n', '<Space>sm', 'Marks' },
      { 'n', '<Space>sM', 'Man Pages' },
      { 'n', '<Space>sq', 'Quickfix List' },
      { 'n', '<Space>sR', 'Resume' },
      { 'n', '<Space>su', 'Undotree' },
      { 'n', '<Space>uC', 'Colorschemes' },
      { 'n', '<Space>bd', 'Delete Buffer' },
      { 'n', '<Space>bo', 'Delete Other Buffers' },
      { 'n', '<Space>bi', 'Delete Invisible Buffers' },
      { 'n', '<Space>ft', 'Terminal (Root Dir)' },
      { 'n', '<Space>fT', 'Terminal (cwd)' },
      { 'n', '<C-/>', 'Terminal (Root Dir)' },
      { 't', '<C-/>', 'Terminal (Root Dir)' },
      { 't', '<C-_>', 'Terminal (Root Dir)' },
    }
    for _, m in ipairs(expected) do
      expect.equality({ m[1], m[2], desc(m[1], m[2]) }, m)
    end
  end)

  it('opens the root pickers at root()', function()
    child.lua('require("util.root").get = function() return "/the/root" end')
    record({ 'picker.pick', 'picker.recent' })
    child.type_keys(' ff', ' /', ' sw', ' fr')
    expect.equality(calls(), {
      { 'picker.pick', 'files', { cwd = '/the/root' } },
      { 'picker.pick', 'grep', { cwd = '/the/root' } },
      { 'picker.pick', 'grep_word', { cwd = '/the/root' } },
      { 'picker.recent', { filter = { cwd = '/the/root' } } },
    })
  end)

  it('opens the cwd pickers without a root', function()
    record({ 'picker.files', 'picker.grep', 'picker.recent' })
    child.type_keys(' fF', ' sG', ' fR')
    expect.equality(calls(), {
      { 'picker.files' },
      { 'picker.grep' },
      { 'picker.recent', { filter = { cwd = true } } },
    })
  end)

  it('opens terminals at root() or the cwd', function()
    child.lua('require("util.root").get = function() return "/the/root" end')
    -- Snacks.terminal() is the module's __call, which forwards to terminal.toggle.
    record({ 'terminal.toggle', 'terminal.focus' })
    child.type_keys(' ft', ' fT', '<C-/>')
    expect.equality(calls(), {
      { 'terminal.toggle', vim.NIL, { cwd = '/the/root' } },
      { 'terminal.toggle' },
      { 'terminal.focus', vim.NIL, { cwd = '/the/root' } },
    })
  end)

  it('deletes buffers through bufdelete', function()
    record({ 'bufdelete.delete', 'bufdelete.other', 'bufdelete.invisible' })
    child.type_keys(' bd', ' bo', ' bi')
    expect.equality(calls(), { { 'bufdelete.delete' }, { 'bufdelete.other' }, { 'bufdelete.invisible' } })
  end)

  it('leaves <C-/> to a sidekick CLI terminal, and focuses the root terminal elsewhere', function()
    record({ 'terminal.focus' })
    local function press() return child.lua_get([[vim.fn.maparg('<C-/>', 't', false, true).callback()]]) end
    child.bo.filetype = 'sidekick_terminal'
    expect.equality(press(), '<C-/>')
    child.bo.filetype = ''
    expect.equality(press(), '')
    expect.equality(child.lua_get('vim.wait(1000, function() return #_G.calls == 1 end)'), true)
  end)

  it('moves to the neighbouring window from a split terminal, not a floating one', function()
    local key = 'require("snacks").config.terminal.win.keys.nav_h[2]'
    expect.equality(child.lua_get(key .. '({ is_floating = function() return true end })'), '<c-h>')
    child.cmd('vsplit | wincmd l')
    expect.equality(child.fn.winnr(), 2)
    child.lua(key .. '({ is_floating = function() return false end })')
    expect.equality(child.lua_get('vim.wait(1000, function() return vim.fn.winnr() == 1 end)'), true)
  end)

  it('tells rename about renames and moves in the mini.files explorer', function()
    record({ 'rename.on_rename_file' })
    for _, event in ipairs({ 'MiniFilesActionRename', 'MiniFilesActionMove' }) do
      child.lua(
        [[vim.api.nvim_exec_autocmds('User', { pattern = ..., data = { from = '/tmp/a.lua', to = '/tmp/b.lua' } })]],
        { event }
      )
    end
    expect.equality(calls(), {
      { 'rename.on_rename_file', '/tmp/a.lua', '/tmp/b.lua' },
      { 'rename.on_rename_file', '/tmp/a.lua', '/tmp/b.lua' },
    })
  end)
end)
