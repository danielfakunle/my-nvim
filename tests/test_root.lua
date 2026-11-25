local expect = MiniTest.expect
local child = require('tests.helpers').new_clean_neovim()

-- A tree in a fresh temp dir: repo/.git, repo/pkg/src/main.lua, repo/lsp/x.lua and plain/file.lua.
local tmp

local function path(rel) return tmp .. '/' .. rel end

before_each(function()
  child.setup()
  tmp = vim.uv.fs_realpath(vim.fs.dirname(vim.fn.tempname())) .. '/root_' .. vim.uv.hrtime()
  for _, dir in ipairs({ 'repo/.git', 'repo/pkg/src', 'repo/lsp', 'plain' }) do
    vim.fn.mkdir(path(dir), 'p')
  end
  for _, file in ipairs({ 'repo/pkg/src/main.lua', 'repo/lsp/x.lua', 'plain/file.lua' }) do
    vim.fn.writefile({}, path(file))
  end
end)

after_each(function() vim.fn.delete(tmp, 'rf') end)

teardown(function() child.stop() end)

local function edit(rel) child.cmd('edit ' .. vim.fn.fnameescape(path(rel))) end

local function root() return child.lua_get('require("util.root")()') end

-- Attach an in-process fake language server to the current buffer, with the given root and workspace folders.
local function attach_lsp(root_dir, folders)
  child.lua(
    [[
    local root_dir, folders = ...
    local function server(dispatchers)
      local closing = false
      return {
        request = function(method, _, callback)
          if method == 'initialize' then callback(nil, { capabilities = {} }) end
          if method == 'shutdown' then callback(nil, vim.NIL) end
          return true, 1
        end,
        notify = function(method)
          if method == 'exit' then dispatchers.on_exit(0, 15) end
          return true
        end,
        is_closing = function() return closing end,
        terminate = function() closing = true end,
      }
    end
    local workspace_folders = folders ~= vim.NIL and vim.tbl_map(function(dir)
      return { uri = vim.uri_from_fname(dir), name = dir }
    end, folders) or nil
    vim.lsp.start({ name = 'fake' .. vim.uv.hrtime(), cmd = server, root_dir = root_dir, workspace_folders = workspace_folders })
    assert(vim.wait(1000, function() return #vim.lsp.get_clients({ bufnr = 0 }) > 0 end), 'fake server never attached')
  ]],
    { root_dir, folders or vim.NIL }
  )
end

describe('root()', function()
  it('falls back to the nearest .git above the buffer', function()
    edit('repo/pkg/src/main.lua')
    expect.equality(root(), path('repo'))
  end)

  it('falls back to the cwd outside a repo', function()
    child.cmd('cd ' .. path('plain'))
    edit('plain/file.lua')
    expect.equality(root(), path('plain'))
  end)

  it('searches upward from the cwd for a buffer with no file', function()
    child.cmd('cd ' .. path('repo/pkg'))
    child.cmd('enew')
    expect.equality(root(), path('repo'))
  end)

  it('prefers an LSP root that contains the buffer', function()
    edit('repo/pkg/src/main.lua')
    attach_lsp(path('repo/pkg'))
    expect.equality(root(), path('repo/pkg'))
  end)

  it('takes the deepest LSP root or workspace folder containing the buffer', function()
    edit('repo/pkg/src/main.lua')
    attach_lsp(path('repo'), { path('repo'), path('repo/pkg/src') })
    expect.equality(root(), path('repo/pkg/src'))
  end)

  it('ignores LSP roots that do not contain the buffer', function()
    edit('repo/pkg/src/main.lua')
    attach_lsp(path('repo/lsp'))
    expect.equality(root(), path('repo'))
  end)

  it("uses a new file's own repo before it's written", function()
    child.cmd('cd ' .. path('plain'))
    edit('repo/pkg/new/dir/file.lua')
    expect.equality(root(), path('repo'))
  end)

  it('takes a buffer number', function()
    edit('repo/pkg/src/main.lua')
    local repo = child.api.nvim_get_current_buf()
    child.cmd('cd ' .. path('plain'))
    edit('plain/file.lua')
    expect.equality(root(), path('plain'))
    expect.equality(child.lua_get('require("util.root")(...)', { repo }), path('repo'))
  end)
end)

describe('root.git()', function()
  it('returns the repo above an LSP root', function()
    edit('repo/pkg/src/main.lua')
    attach_lsp(path('repo/pkg'))
    expect.equality(child.lua_get('require("util.root").git()'), path('repo'))
  end)

  it('returns root() outside a repo', function()
    child.cmd('cd ' .. path('plain'))
    edit('plain/file.lua')
    expect.equality(child.lua_get('require("util.root").git()'), path('plain'))
  end)
end)
