local expect = MiniTest.expect
local child = require('tests.helpers').new_clean_neovim()

-- Projects in a fresh temp dir, built per test from { [relative path] = lines }.
local tmp

local function path(rel) return tmp .. '/' .. rel end

local function tree(files)
  for rel, lines in pairs(files) do
    vim.fn.mkdir(vim.fs.dirname(path(rel)), 'p')
    vim.fn.writefile(type(lines) == 'table' and lines or { lines }, path(rel))
  end
end

local function package_json(t) return vim.json.encode(t) end

before_each(function()
  child.setup()
  tmp = vim.uv.fs_realpath(vim.fs.dirname(vim.fn.tempname())) .. '/project_' .. vim.uv.hrtime()
  vim.fn.mkdir(tmp, 'p')
end)

after_each(function() vim.fn.delete(tmp, 'rf') end)

teardown(function() child.stop() end)

-- Project detection's answer for a buffer named rel, added without loading it (so no filetype, no LSP).
local function major(rel)
  return child.lua_get('require("util.project").typescript_major(vim.fn.bufadd(...))', { path(rel) })
end

local function legacy(rel)
  return child.lua_get('require("util.project").typescript_legacy(vim.fn.bufadd(...))', { path(rel) })
end

describe('project.typescript_major()', function()
  it('reads the installed typescript version', function()
    tree({
      ['app/node_modules/typescript/package.json'] = package_json({ name = 'typescript', version = '5.9.3' }),
      ['app/package.json'] = package_json({ devDependencies = { typescript = '^7.0.0' } }),
    })
    expect.equality(major('app/src/index.ts'), 5)
  end)

  it('finds an installed typescript above a workspace package', function()
    tree({
      ['repo/node_modules/typescript/package.json'] = package_json({ version = '7.0.2' }),
      ['repo/packages/web/package.json'] = package_json({ name = 'web' }),
    })
    expect.equality(major('repo/packages/web/src/main.tsx'), 7)
  end)

  it('takes the nearest installed typescript, per file in a monorepo with mixed versions', function()
    tree({
      ['repo/node_modules/typescript/package.json'] = package_json({ version = '7.0.2' }),
      ['repo/packages/legacy/node_modules/typescript/package.json'] = package_json({ version = '6.0.0' }),
    })
    expect.equality(major('repo/packages/web/a.ts'), 7)
    expect.equality(major('repo/packages/legacy/a.ts'), 6)
  end)

  it('falls back to the lower bound of the package.json typescript range', function()
    for range, expected in pairs({
      ['^5.4.2'] = 5,
      ['~6.0'] = 6,
      ['>=4.8 <6'] = 4,
      ['7.0.2'] = 7,
      ['npm:typescript@^7'] = 7,
    }) do
      local dir = 'app_' .. vim.uv.hrtime()
      tree({ [dir .. '/package.json'] = package_json({ devDependencies = { typescript = range } }) })
      expect.equality({ range, major(dir .. '/a.ts') }, { range, expected })
    end
  end)

  it('reads dependencies and peerDependencies too', function()
    tree({
      ['a/package.json'] = package_json({ dependencies = { typescript = '^5' } }),
      ['b/package.json'] = package_json({ peerDependencies = { typescript = '^6' } }),
    })
    expect.equality(major('a/x.ts'), 5)
    expect.equality(major('b/x.ts'), 6)
  end)

  it('skips package.json files that do not declare typescript', function()
    tree({
      ['repo/package.json'] = package_json({ devDependencies = { typescript = '^5.8' } }),
      ['repo/packages/web/package.json'] = package_json({ name = 'web' }),
    })
    expect.equality(major('repo/packages/web/x.ts'), 5)
  end)

  it('is unknown without typescript, or for a range with no lower bound', function()
    tree({
      ['none/package.json'] = package_json({ name = 'none' }),
      ['latest/package.json'] = package_json({ devDependencies = { typescript = 'latest' } }),
      ['any/package.json'] = package_json({ devDependencies = { typescript = '*' } }),
      ['workspace/package.json'] = package_json({ devDependencies = { typescript = 'workspace:*' } }),
      ['broken/package.json'] = '{ not json',
      ['broken/node_modules/typescript/package.json'] = '{ not json',
    })
    for _, dir in ipairs({ 'none', 'latest', 'any', 'workspace', 'broken', 'nothing' }) do
      expect.equality({ dir, major(dir .. '/x.ts') }, { dir, vim.NIL })
    end
  end)

  it(
    'is unknown for a buffer with no file',
    function()
      expect.equality(
        child.lua_get('require("util.project").typescript_major(vim.api.nvim_create_buf(false, true))'),
        vim.NIL
      )
    end
  )

  it('answers for a directory, starting the search in it', function()
    tree({
      ['app/package.json'] = package_json({ devDependencies = { typescript = '^7' } }),
      ['app/legacy/package.json'] = package_json({ devDependencies = { typescript = '^5' } }),
    })
    expect.equality(child.lua_get('require("util.project").typescript_major(...)', { path('app/legacy') }), 5)
    expect.equality(child.lua_get('require("util.project").typescript_major(...)', { path('app') }), 7)
  end)

  it('defaults to the current buffer', function()
    tree({ ['app/package.json'] = package_json({ devDependencies = { typescript = '^6' } }) })
    child.cmd('noautocmd edit ' .. path('app/a.ts'))
    expect.equality(child.lua_get('require("util.project").typescript_major()'), 6)
    expect.equality(child.lua_get('require("util.project").typescript_major(0)'), 6)
  end)

  it('remembers the answer per directory', function()
    tree({ ['app/package.json'] = package_json({ devDependencies = { typescript = '^5' } }) })
    expect.equality(major('app/a.ts'), 5)
    tree({ ['app/package.json'] = package_json({ devDependencies = { typescript = '^7' } }) })
    expect.equality(major('app/b.ts'), 5)
    expect.equality(major('app/sub/c.ts'), 7)
  end)

  it('forgets the answers when Neovim regains focus or a package.json is written', function()
    tree({ ['app/package.json'] = package_json({ devDependencies = { typescript = '^5' } }) })
    expect.equality(major('app/a.ts'), 5)
    tree({ ['app/package.json'] = package_json({ devDependencies = { typescript = '^7' } }) })
    child.api.nvim_exec_autocmds('FocusGained', {})
    expect.equality(major('app/a.ts'), 7)

    tree({ ['app/package.json'] = package_json({ devDependencies = { typescript = '^6' } }) })
    child.api.nvim_exec_autocmds('BufWritePost', { pattern = path('app/notes.txt') })
    expect.equality(major('app/a.ts'), 7)
    child.api.nvim_exec_autocmds('BufWritePost', { pattern = path('app/package.json') })
    expect.equality(major('app/a.ts'), 6)
  end)
end)

describe('project.typescript_legacy()', function()
  it('is true only when the major is known and older than 7', function()
    tree({
      ['old/package.json'] = package_json({ devDependencies = { typescript = '^6.0' } }),
      ['new/package.json'] = package_json({ devDependencies = { typescript = '^7.0' } }),
    })
    expect.equality(legacy('old/x.ts'), true)
    expect.equality(legacy('new/x.ts'), false)
    expect.equality(legacy('unknown/x.ts'), false)
  end)
end)

describe('project cache', function()
  it('creates the autocmd that clears it on first use, not when required', function()
    local groups = [[
      local ok, autocmds = pcall(vim.api.nvim_get_autocmds, { group = 'config_project' })
      return ok and #autocmds or 0
    ]]
    child.lua('require("util.project")')
    expect.equality(child.lua(groups), 0)
    major('app/a.ts')
    expect.equality(child.lua(groups) > 0, true)
  end)
end)
