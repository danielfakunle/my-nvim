local expect = MiniTest.expect
local child = require('tests.helpers').new_config_neovim()

before_each(function() child.setup() end)

teardown(function() child.stop() end)

local function desc(mode, lhs)
  return child.lua('local lhs, mode = ...; return vim.fn.maparg(lhs, mode, false, true).desc', { lhs, mode })
end

local function expect_descs(expected)
  for _, m in ipairs(expected) do
    expect.equality({ m[1], m[2], desc(m[1], m[2]) }, m)
  end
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

-- A temp git repo with a committed five-line file whose third and fourth lines are then changed. Returns the file.
local function make_repo()
  local dir = child.fn.resolve(child.fn.tempname())
  child.fn.mkdir(dir, 'p')
  local file = dir .. '/file.txt'
  child.fn.writefile({ 'a', 'b', 'c', 'd', 'e' }, file)
  for _, args in ipairs({ { 'init', '-q' }, { 'add', 'file.txt' }, { 'commit', '-qm', 'init' } }) do
    child.fn.system(vim.list_extend({ 'git', '-C', dir, '-c', 'user.name=t', '-c', 'user.email=t@t' }, args))
    expect.equality({ args[1], child.v.shell_error }, { args[1], 0 })
  end
  child.fn.writefile({ 'a', 'b', 'C', 'D', 'e' }, file)
  return file
end

-- Edit the file and wait until gitsigns has attached and found its hunk.
local function edit_attached(file)
  child.cmd('edit ' .. file)
  local attached = child.lua_get([[vim.wait(5000, function()
    return vim.b.gitsigns_status_dict ~= nil and #(require('gitsigns').get_hunks() or {}) > 0
  end)]])
  expect.equality(attached, true)
end

describe('gitsigns', function()
  it('maps the hunk keys in a buffer it attaches to', function()
    edit_attached(make_repo())
    expect_descs({
      { 'n', ']h', 'Next Hunk' },
      { 'n', '[h', 'Prev Hunk' },
      { 'n', ']H', 'Last Hunk' },
      { 'n', '[H', 'First Hunk' },
      { 'n', '<Space>ghs', 'Stage Hunk' },
      { 'x', '<Space>ghs', 'Stage Hunk' },
      { 'n', '<Space>ghr', 'Reset Hunk' },
      { 'x', '<Space>ghr', 'Reset Hunk' },
      { 'n', '<Space>ghS', 'Stage Buffer' },
      { 'n', '<Space>ghu', 'Undo Stage Hunk' },
      { 'n', '<Space>ghR', 'Reset Buffer' },
      { 'n', '<Space>ghp', 'Preview Hunk Inline' },
      { 'n', '<Space>ghb', 'Blame Line' },
      { 'n', '<Space>ghB', 'Blame Buffer' },
      { 'n', '<Space>ghd', 'Diff This' },
      { 'n', '<Space>ghD', 'Diff This ~' },
      { 'o', 'ih', 'Select Hunk' },
      { 'x', 'ih', 'Select Hunk' },
    })
  end)

  it('maps nothing in a buffer outside a git repo', function()
    expect.equality(child.fn.maparg(']h', 'n'), '')
    expect.equality(child.fn.maparg('<Space>ghs', 'n'), '')
  end)

  it('jumps to hunks with ]h and [h', function()
    edit_attached(make_repo())
    -- Not type_keys: gitsigns' `silent! foldopen!` sets v:errmsg when there's no fold, which type_keys reports.
    child.api.nvim_input(']h')
    expect.equality(child.lua_get('vim.wait(1000, function() return vim.fn.line(".") == 3 end)'), true)
    child.api.nvim_input('G[h')
    expect.equality(child.lua_get('vim.wait(1000, function() return vim.fn.line(".") == 4 end)'), true)
  end)

  it('selects the hunk with ih', function()
    edit_attached(make_repo())
    -- Visual, not a yank: 'clipboard' is unnamedplus, and a test must not touch the real clipboard. feedkeys with
    -- 'x', not type_keys: select_hunk blocks in vim.wait(), which serves the next RPC request (reading the marks)
    -- before the hunk is selected.
    child.lua([[vim.api.nvim_feedkeys(vim.keycode('3Gvih<Esc>'), 'mx', false)]])
    expect.equality({ child.fn.line("'<"), child.fn.line("'>") }, { 3, 4 })
  end)

  it('follows diff hunks instead of git hunks in diff mode', function()
    -- The git hunk is on lines 3-4; diffed against this scratch buffer, the only diff hunk is on line 5.
    edit_attached(make_repo())
    child.cmd('vnew')
    child.api.nvim_buf_set_lines(0, 0, -1, false, { 'a', 'b', 'C', 'D', 'E' })
    child.cmd('diffthis | wincmd p | diffthis')
    child.type_keys('gg', ']h')
    expect.equality(child.fn.line('.'), 5)
    child.type_keys('gg', '[h')
    expect.equality(child.fn.line('.'), 1)
    child.type_keys('G', '[h')
    expect.equality(child.fn.line('.'), 5)
  end)

  it('toggles the signs with <leader>uG', function()
    expect.equality(desc('n', '<Space>uG'), 'Toggle Git Signs')
    local signcolumn = 'require("gitsigns.config").config.signcolumn'
    expect.equality(child.lua_get(signcolumn), true)
    child.type_keys(' uG')
    expect.equality(child.lua_get(signcolumn), false)
    child.type_keys(' uG')
    expect.equality(child.lua_get(signcolumn), true)
  end)
end)

describe('snacks git', function()
  it(
    'maps the lazygit, picker and browse keys',
    function()
      expect_descs({
        { 'n', '<Space>gg', 'Lazygit (Root Dir)' },
        { 'n', '<Space>gG', 'Lazygit (cwd)' },
        { 'n', '<Space>gl', 'Git Log' },
        { 'n', '<Space>gL', 'Git Log (cwd)' },
        { 'n', '<Space>gb', 'Git Blame Line' },
        { 'n', '<Space>gf', 'Git Current File History' },
        { 'n', '<Space>gB', 'Git Browse (open)' },
        { 'x', '<Space>gB', 'Git Browse (open)' },
        { 'n', '<Space>gY', 'Git Browse (copy)' },
        { 'x', '<Space>gY', 'Git Browse (copy)' },
        { 'n', '<Space>gd', 'Git Diff (hunks)' },
        { 'n', '<Space>gD', 'Git Diff (origin)' },
        { 'n', '<Space>gs', 'Git Status' },
        { 'n', '<Space>gS', 'Git Stash' },
        { 'n', '<Space>gi', 'GitHub Issues (open)' },
        { 'n', '<Space>gI', 'GitHub Issues (all)' },
        { 'n', '<Space>gp', 'GitHub Pull Requests (open)' },
        { 'n', '<Space>gP', 'GitHub Pull Requests (all)' },
      })
    end
  )

  it('opens lazygit and the git log at the git root, or the cwd', function()
    child.lua('require("util.root").git = function() return "/the/repo" end')
    -- Snacks.lazygit() is the module's __call, which forwards to lazygit.open.
    record({ 'lazygit.open', 'picker.git_log' })
    child.type_keys(' gg', ' gG', ' gl', ' gL')
    expect.equality(calls(), {
      { 'lazygit.open', { cwd = '/the/repo' } },
      { 'lazygit.open' },
      { 'picker.git_log', { cwd = '/the/repo' } },
      { 'picker.git_log' },
    })
  end)

  it('opens the git pickers', function()
    record({
      'picker.git_log_line',
      'picker.git_log_file',
      'picker.git_diff',
      'picker.git_status',
      'picker.git_stash',
      'picker.gh_issue',
      'picker.gh_pr',
    })
    child.type_keys(' gb', ' gf', ' gd', ' gD', ' gs', ' gS', ' gi', ' gI', ' gp', ' gP')
    expect.equality(calls(), {
      { 'picker.git_log_line' },
      { 'picker.git_log_file' },
      { 'picker.git_diff' },
      { 'picker.git_diff', { base = 'origin', group = true } },
      { 'picker.git_status' },
      { 'picker.git_stash' },
      { 'picker.gh_issue' },
      { 'picker.gh_issue', { state = 'all' } },
      { 'picker.gh_pr' },
      { 'picker.gh_pr', { state = 'all' } },
    })
  end)

  it('browses, or copies the URL to the + register', function()
    -- Snacks.gitbrowse() is the module's __call, which forwards to gitbrowse.open. Stub setreg so the
    -- test never touches the real clipboard.
    child.lua([[
      _G.calls = {}
      require('snacks').gitbrowse.open = function(opts)
        table.insert(_G.calls, { 'gitbrowse.open', opts and opts.notify })
        if opts then opts.open('https://example.com/x') end
      end
      vim.fn.setreg = function(reg, value) table.insert(_G.calls, { 'setreg', reg, value }) end
    ]])
    child.type_keys(' gB', ' gY')
    expect.equality(calls(), {
      { 'gitbrowse.open' },
      { 'gitbrowse.open', false },
      { 'setreg', '+', 'https://example.com/x' },
    })
  end)
end)
