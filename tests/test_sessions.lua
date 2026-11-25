local expect = MiniTest.expect
local child = require('tests.helpers').new_config_neovim()

before_each(function() child.setup() end)

teardown(function() child.stop() end)

local function desc(lhs) return child.lua_get('vim.fn.maparg(..., "n", false, true).desc', { lhs }) end

-- A project directory holding a file, made the cwd. Sessions go to a fresh directory, not deps/xdg.
local function make_project()
  local project = child.fn.resolve(child.fn.tempname())
  child.fn.mkdir(project, 'p')
  child.fn.writefile({ 'hello' }, project .. '/file.txt')
  child.fn.chdir(project)
  return project
end

local function use_session_dir()
  local dir = child.fn.resolve(child.fn.tempname())
  child.fn.mkdir(dir, 'p')
  child.lua('MiniSessions.config.directory = ...', { dir })
  return dir
end

-- The session file of a project: its path with `~` for home and `%` for `/`.
local function session_file(dir, project) return dir .. '/' .. (vim.fn.fnamemodify(project, ':~'):gsub('/', '%%')) end

local function leave() child.cmd('doautocmd config_sessions VimLeavePre') end

-- Write a session for a fresh project with its file open, then leave it for an empty buffer in another directory.
local function saved_project(dir)
  local project = make_project()
  child.cmd('edit file.txt')
  leave()
  expect.equality(vim.fn.filereadable(session_file(dir, project)), 1)
  child.cmd('silent! %bwipeout!')
  child.fn.chdir(child.fn.resolve(child.fn.tempname():match('.*/')))
  return project
end

describe('sessions', function()
  it('configures mini.sessions for global sessions only', function()
    local config = child.lua([[
      local c = MiniSessions.config
      return { autoread = c.autoread, autowrite = c.autowrite, file = c.file, directory = c.directory }
    ]])
    expect.equality(config.autoread, false)
    expect.equality(config.autowrite, false)
    expect.equality(config.file, '')
    expect.equality(config.directory, child.fn.stdpath('data') .. '/session')
  end)

  it('maps <leader>q*', function()
    expect.equality(desc(' qs'), 'Restore Session')
    expect.equality(desc(' qS'), 'Select Session')
    expect.equality(desc(' ql'), 'Restore Last Session')
    expect.equality(desc(' qd'), "Don't Save Current Session")
  end)

  it('writes the cwd session on exit when a listed buffer is a file', function()
    local dir = use_session_dir()
    local project = make_project()
    child.cmd('edit file.txt')
    leave()
    expect.equality(vim.fn.filereadable(session_file(dir, project)), 1)
  end)

  it('writes nothing on exit without a file on disk', function()
    local dir = use_session_dir()
    make_project()
    child.cmd('edit not-yet-written.txt')
    child.cmd('help')
    leave()
    expect.equality(vim.fn.readdir(dir), {})
  end)

  it('writes nothing on exit after <leader>qd', function()
    local dir = use_session_dir()
    make_project()
    child.cmd('edit file.txt')
    child.type_keys(' qd')
    leave()
    expect.equality(vim.fn.readdir(dir), {})
  end)

  it('restores the cwd session with <leader>qs', function()
    local dir = use_session_dir()
    local project = saved_project(dir)
    child.fn.chdir(project)
    child.type_keys(' qs')
    expect.equality(child.api.nvim_buf_get_name(0), project .. '/file.txt')
    expect.equality(child.v.errmsg, '')
  end)

  it('warns when the cwd has no session', function()
    use_session_dir()
    make_project()
    child.type_keys(' qs')
    expect.equality(child.v.errmsg, '')
    expect.equality(child.cmd_capture('messages'):find('No session for', 1, true) ~= nil, true)
  end)

  it('restores the latest session with <leader>ql', function()
    local dir = use_session_dir()
    local older = saved_project(dir)
    local newer = saved_project(dir)
    -- Session times are in seconds: age the first one so the order doesn't depend on the clock.
    local past = os.time() - 60
    vim.uv.fs_utime(session_file(dir, older), past, past)
    child.type_keys(' ql')
    expect.equality(child.fn.getcwd(), newer)
    expect.equality(child.api.nvim_buf_get_name(0), newer .. '/file.txt')
  end)

  it('selects a session with <leader>qS', function()
    local dir = use_session_dir()
    local project = saved_project(dir)
    saved_project(dir)
    child.lua(
      [[
      local name = ...
      vim.ui.select = function(items, _, on_choice)
        _G.items = items
        on_choice(name)
      end
    ]],
      { vim.fs.basename(session_file(dir, project)) }
    )
    child.type_keys(' qS')
    expect.equality(#child.lua_get('_G.items'), 2)
    expect.equality(child.fn.getcwd(), project)
  end)

  it('writes the session being left when switching to another', function()
    local dir = use_session_dir()
    local other = saved_project(dir)
    local project = make_project()
    child.cmd('edit file.txt')
    child.lua('MiniSessions.read(...)', { vim.fs.basename(session_file(dir, other)) })
    expect.equality(child.fn.getcwd(), other)
    expect.equality(vim.fn.filereadable(session_file(dir, project)), 1)
  end)
end)
