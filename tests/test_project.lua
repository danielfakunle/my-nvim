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

  it('stops at the nearest package.json that declares typescript, even with a range that has no lower bound', function()
    tree({
      ['repo/package.json'] = package_json({ devDependencies = { typescript = '^5.8' } }),
      ['repo/packages/web/package.json'] = package_json({ devDependencies = { typescript = 'latest' } }),
    })
    expect.equality(major('repo/packages/web/x.ts'), vim.NIL)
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

-- Project detection called with a buffer named rel (added, never loaded) as its source, then the rest of args.
local function ask(fn, rel, ...)
  return child.lua(
    'local fn, file = ...; return require("util.project")[fn](vim.fn.bufadd(file), select(3, ...))',
    { fn, path(rel), ... }
  )
end

describe('project.nearest_config()', function()
  -- The markers work as in vim.fs.root(): an earlier entry beats a nearer later one, and a nested list is a group of
  -- equal priority, where the nearest directory wins (then the first name in it).
  it('lets an earlier name win over a nearer later one, as vim.fs.root() does', function()
    tree({ ['repo/a.json'] = '{}', ['repo/packages/web/b.json'] = '{}' })
    expect.equality(ask('nearest_config', 'repo/packages/web/src/x.ts', { 'a.json', 'b.json' }, '/'), path('repo'))
    expect.equality(
      ask('nearest_config', 'repo/packages/web/src/x.ts', { 'c.json', 'b.json', 'a.json' }, '/'),
      path('repo/packages/web')
    )
    expect.equality(ask('nearest_config', 'repo/x.ts', { 'c.json' }, '/'), vim.NIL)
  end)

  it('finds the nearest directory for a group of names of equal priority', function()
    tree({ ['repo/a.json'] = '{}', ['repo/b.json'] = '{}', ['repo/packages/web/b.json'] = '{}' })
    expect.equality(
      ask('nearest_config', 'repo/packages/web/src/x.ts', { { 'a.json', 'b.json' } }, '/'),
      path('repo/packages/web')
    )
    expect.equality(ask('nearest_config', 'repo/packages/api/x.ts', { { 'a.json', 'b.json' } }, '/'), path('repo'))
  end)

  it('takes the directory of a name with a path in it', function()
    tree({ ['site/theme/static_src/tailwind.config.js'] = '' })
    expect.equality(
      ask('nearest_config', 'site/index.html', { 'theme/static_src/tailwind.config.js' }, '/'),
      path('site/theme/static_src')
    )
  end)

  it('searches no higher than the stopping point', function()
    tree({ ['a.json'] = '{}', ['repo/packages/web/x.ts'] = '' })
    expect.equality(ask('nearest_config', 'repo/packages/web/x.ts', { 'a.json' }, path('repo')), vim.NIL)
    expect.equality(ask('nearest_config', 'repo/packages/web/x.ts', { 'a.json' }, '/'), tmp)
  end)
end)

describe('project.oxlint_root()', function()
  it('is the directory of an oxlint config', function()
    for _, config in ipairs({ '.oxlintrc.json', '.oxlintrc.jsonc', 'oxlint.config.ts' }) do
      local dir = 'app_' .. vim.uv.hrtime()
      tree({ [dir .. '/' .. config] = '{}' })
      expect.equality({ config, ask('oxlint_root', dir .. '/src/a.ts') }, { config, path(dir) })
    end
  end)

  it('is nil without an oxlint config, even when oxlint is a dependency', function()
    tree({ ['plain/package.json'] = package_json({ devDependencies = { oxlint = '^1' } }) })
    expect.equality(ask('oxlint_root', 'plain/a.ts'), vim.NIL)
  end)

  it("prefers the repo's top-level config to a nested one", function()
    tree({ ['repo/.git/HEAD'] = 'ref: refs/heads/main', ['repo/oxlint.config.ts'] = '' })
    tree({ ['repo/packages/web/.oxlintrc.json'] = '{}' })
    expect.equality(ask('oxlint_root', 'repo/packages/web/a.ts'), path('repo'))
  end)

  it('uses the nearest config when the repo has none at the top', function()
    tree({ ['repo/.git/HEAD'] = 'ref: refs/heads/main', ['repo/packages/web/.oxlintrc.json'] = '{}' })
    expect.equality(ask('oxlint_root', 'repo/packages/web/src/a.ts'), path('repo/packages/web'))
    expect.equality(ask('oxlint_root', 'repo/packages/api/a.ts'), vim.NIL)
  end)

  it('gives the config names precedence over nearness: .oxlintrc.json, .oxlintrc.jsonc, oxlint.config.ts', function()
    tree({ ['repo/.oxlintrc.json'] = '{}', ['repo/packages/web/oxlint.config.ts'] = '' })
    expect.equality(ask('oxlint_root', 'repo/packages/web/a.ts'), path('repo'))
    tree({
      ['git/.git/HEAD'] = 'ref: refs/heads/main',
      ['git/packages/.oxlintrc.jsonc'] = '{}',
      ['git/packages/web/oxlint.config.ts'] = '',
    })
    expect.equality(ask('oxlint_root', 'git/packages/web/src/a.ts'), path('git/packages'))
  end)

  it('counts a git worktree (a .git file) as the repo', function()
    tree({ ['wt/.git'] = 'gitdir: /elsewhere', ['wt/.oxlintrc.json'] = '{}', ['wt/web/.oxlintrc.json'] = '{}' })
    expect.equality(ask('oxlint_root', 'wt/web/a.ts'), path('wt'))
  end)
end)

describe('project.monorepo_root()', function()
  it('is the nearest directory with a workspace marker', function()
    for _, marker in ipairs({ 'pnpm-workspace.yaml', 'turbo.json', 'nx.json' }) do
      local repo = 'repo_' .. vim.uv.hrtime()
      tree({ [repo .. '/' .. marker] = '{}', [repo .. '/packages/ui/package.json'] = '{}' })
      expect.equality({ marker, ask('monorepo_root', repo .. '/packages/ui/a.tsx') }, { marker, path(repo) })
    end
  end)

  it('counts a package.json with a top-level "workspaces" field', function()
    tree({
      ['ws/package.json'] = package_json({ workspaces = { 'packages/*' } }),
      ['ws/packages/ui/package.json'] = '{}',
      ['app/.git/HEAD'] = 'x',
      ['app/package.json'] = package_json({ config = { workspaces = {} } }),
    })
    expect.equality(ask('monorepo_root', 'ws/packages/ui/a.tsx'), path('ws'))
    expect.equality(ask('monorepo_root', 'app/a.tsx'), vim.NIL)
  end)

  it('is nil for a lone package or a repo that is not a JS monorepo', function()
    tree({ ['repo/.git/HEAD'] = 'ref: refs/heads/main', ['repo/package.json'] = '{}', ['broken/package.json'] = '{' })
    expect.equality(ask('monorepo_root', 'repo/index.html'), vim.NIL)
    expect.equality(ask('monorepo_root', 'broken/a.ts'), vim.NIL)
    expect.equality(ask('monorepo_root', 'nothing/a.css'), vim.NIL)
  end)

  it('searches no higher than the git repo', function()
    -- A stray workspace marker above the repo, as in ~/Developer.
    tree({ ['turbo.json'] = '{}', ['repo/.git/HEAD'] = 'ref: refs/heads/main', ['repo/package.json'] = '{}' })
    expect.equality(ask('monorepo_root', 'repo/index.html'), vim.NIL)
    expect.equality(ask('monorepo_root', 'loose/index.html'), tmp)
  end)

  it('remembers the package.json it read until one is written', function()
    tree({ ['repo/.git/HEAD'] = 'x', ['repo/package.json'] = '{}' })
    expect.equality(ask('monorepo_root', 'repo/a.ts'), vim.NIL)
    tree({ ['repo/package.json'] = package_json({ workspaces = { 'packages/*' } }) })
    expect.equality(ask('monorepo_root', 'repo/sub/a.ts'), vim.NIL)
    child.api.nvim_exec_autocmds('BufWritePost', { pattern = path('repo/package.json') })
    expect.equality(ask('monorepo_root', 'repo/a.ts'), path('repo'))
  end)
end)

describe('project.tailwind_root()', function()
  it('is the directory of a Tailwind or PostCSS config', function()
    for _, config in ipairs({ 'tailwind.config.js', 'tailwind.config.ts', 'postcss.config.cjs', 'postcss.config.mjs' }) do
      local dir = 'app_' .. vim.uv.hrtime()
      tree({ [dir .. '/' .. config] = 'export default {}' })
      expect.equality({ config, ask('tailwind_root', dir .. '/src/index.html') }, { config, path(dir) })
    end
    tree({ ['site/theme/static_src/tailwind.config.js'] = '' })
    expect.equality(ask('tailwind_root', 'site/templates/base.html'), path('site/theme/static_src'))
  end)

  it('counts the nearest package.json when it mentions tailwindcss anywhere', function()
    tree({
      ['vite/package.json'] = package_json({ devDependencies = { ['@tailwindcss/vite'] = '^4' } }),
      ['cli/package.json'] = package_json({ scripts = { css = 'tailwindcss -i in.css -o out.css' } }),
      ['json5/package.json5'] = "{ dependencies: { tailwindcss: '^4' } }",
      ['plain/package.json'] = package_json({ dependencies = { react = '^19' } }),
    })
    expect.equality(ask('tailwind_root', 'vite/src/App.tsx'), path('vite'))
    expect.equality(ask('tailwind_root', 'cli/a.css'), path('cli'))
    expect.equality(ask('tailwind_root', 'json5/a.css'), path('json5'))
    expect.equality(ask('tailwind_root', 'plain/a.css'), vim.NIL)
  end)

  it('looks at no package.json above the nearest one', function()
    tree({
      ['repo/package.json'] = package_json({ devDependencies = { tailwindcss = '^4' } }),
      ['repo/packages/ui/package.json'] = '{}',
    })
    expect.equality(ask('tailwind_root', 'repo/packages/ui/a.tsx'), vim.NIL)
    expect.equality(ask('tailwind_root', 'repo/src/a.tsx'), path('repo'))
  end)

  it('counts the nearest mix.lock or Gemfile.lock when it mentions tailwind', function()
    tree({
      ['phoenix/mix.lock'] = '  "tailwind": {:hex, :tailwind, "0.2.4"},',
      ['rails/Gemfile.lock'] = '    tailwindcss-rails (4.2.0)',
      ['plain/Gemfile.lock'] = '    rails (8.0.0)',
      ['nested/Gemfile.lock'] = '    tailwindcss-rails (4.2.0)',
      ['nested/engine/Gemfile.lock'] = '    rails (8.0.0)',
    })
    expect.equality(ask('tailwind_root', 'phoenix/assets/app.css'), path('phoenix'))
    expect.equality(ask('tailwind_root', 'rails/app/views/a.html'), path('rails'))
    expect.equality(ask('tailwind_root', 'plain/a.html'), vim.NIL)
    expect.equality(ask('tailwind_root', 'nested/engine/a.html'), vim.NIL)
  end)

  it('takes the nearest directory with any of them, searching up to /', function()
    tree({
      ['tailwind.config.js'] = '',
      ['repo/packages/web/package.json'] = package_json({ dependencies = { tailwindcss = '^4' } }),
    })
    expect.equality(ask('tailwind_root', 'repo/packages/web/a.tsx'), path('repo/packages/web'))
    expect.equality(ask('tailwind_root', 'repo/packages/api/a.tsx'), tmp)
  end)

  it(
    'is nil for a buffer with no file',
    function()
      expect.equality(
        child.lua_get('require("util.project").tailwind_root(vim.api.nvim_create_buf(false, true))'),
        vim.NIL
      )
    end
  )
end)

-- formatter_config()'s two answers, as a list (a nil first answer would drop the second over RPC).
local function formatter_config(rel)
  return child.lua('return { require("util.project").formatter_config(vim.fn.bufadd(...)) }', { path(rel) })
end

describe('project.formatter_config()', function()
  it("is Prettier's, with its directory, for each kind of Prettier config", function()
    for _, config in ipairs({ '.prettierrc', '.prettierrc.json', '.prettierrc.yaml', 'prettier.config.mjs' }) do
      local dir = 'app_' .. vim.uv.hrtime()
      tree({ [dir .. '/' .. config] = '{}' })
      expect.equality({ config, formatter_config(dir .. '/src/a.ts') }, { config, { 'prettier', path(dir) } })
    end
  end)

  it('counts a "prettier" key in package.json as a Prettier config', function()
    tree({
      ['app/package.json'] = package_json({ prettier = { semi = false } }),
      ['plain/package.json'] = package_json({ name = 'plain' }),
    })
    expect.equality(formatter_config('app/a.ts'), { 'prettier', path('app') })
    expect.equality(formatter_config('plain/a.ts'), {})
  end)

  it("is oxfmt's for each kind of oxfmt config", function()
    for _, config in ipairs({ '.oxfmtrc.json', '.oxfmtrc.jsonc', 'oxfmt.config.ts', 'oxfmt.config.mts' }) do
      local dir = 'app_' .. vim.uv.hrtime()
      tree({ [dir .. '/' .. config] = '{}' })
      expect.equality({ config, formatter_config(dir .. '/a.ts') }, { config, { 'oxfmt', path(dir) } })
    end
  end)

  it('gives oxfmt a tie: both configs in one directory', function()
    for _, config in ipairs({ '.oxfmtrc.json', '.oxfmtrc.jsonc', 'oxfmt.config.ts', 'oxfmt.config.mts' }) do
      local dir = 'app_' .. vim.uv.hrtime()
      tree({ [dir .. '/.prettierrc'] = '{}', [dir .. '/' .. config] = '{}' })
      expect.equality({ config, formatter_config(dir .. '/a.ts') }, { config, { 'oxfmt', path(dir) } })
    end
  end)

  it('lets the nearer config win in a monorepo', function()
    tree({ ['repo/.oxfmtrc.json'] = '{}', ['repo/packages/web/.prettierrc'] = '{}' })
    expect.equality(formatter_config('repo/packages/web/a.ts'), { 'prettier', path('repo/packages/web') })
    expect.equality(formatter_config('repo/packages/api/a.ts'), { 'oxfmt', path('repo') })
    tree({ ['mono/.prettierrc'] = '{}', ['mono/packages/web/.oxfmtrc.json'] = '{}' })
    expect.equality(formatter_config('mono/packages/web/a.ts'), { 'oxfmt', path('mono/packages/web') })
    expect.equality(formatter_config('mono/packages/api/a.ts'), { 'prettier', path('mono') })
  end)

  it('gives the oxfmt config names precedence over nearness, as the oxfmt rule always has', function()
    -- The oxfmt config is .oxfmtrc.json's directory (listed first), not the nearer oxfmt.config.ts's, so the Prettier
    -- config between them is the nearer one.
    tree({
      ['repo/.oxfmtrc.json'] = '{}',
      ['repo/web/.prettierrc'] = '{}',
      ['repo/web/oxfmt.config.ts'] = '',
    })
    expect.equality(formatter_config('repo/web/a.ts'), { 'prettier', path('repo/web') })
    tree({ ['alone/.oxfmtrc.jsonc'] = '{}', ['alone/web/oxfmt.config.mts'] = '' })
    expect.equality(formatter_config('alone/web/a.ts'), { 'oxfmt', path('alone') })
    tree({ ['near/oxfmt.config.ts'] = '', ['near/web/.oxfmtrc.json'] = '{}' })
    expect.equality(formatter_config('near/web/a.ts'), { 'oxfmt', path('near/web') })
  end)

  it("takes the nearest Prettier config, whatever its name (conform's prettier cwd)", function()
    tree({ ['repo/.prettierrc'] = '{}', ['repo/web/prettier.config.mjs'] = '', ['repo/web/.oxfmtrc.json'] = '{}' })
    tree({ ['repo/web/ui/prettier.config.mts'] = '' })
    expect.equality(formatter_config('repo/web/ui/a.ts'), { 'prettier', path('repo/web/ui') })
    tree({ ['pkg/.prettierrc'] = '{}', ['pkg/web/package.json'] = package_json({ prettier = 'shared-config' }) })
    expect.equality(formatter_config('pkg/web/a.ts'), { 'prettier', path('pkg/web') })
  end)

  it('counts any directory entry with a Prettier config name, even a dangling symlink, as conform does', function()
    tree({ ['app/.oxfmtrc.json'] = '{}' })
    vim.fn.mkdir(path('app/web'), 'p')
    vim.uv.fs_symlink(path('missing/.prettierrc'), path('app/web/.prettierrc'))
    expect.equality(formatter_config('app/web/a.ts'), { 'prettier', path('app/web') })
  end)

  it('is nil without either config', function() expect.equality(formatter_config('nothing/a.ts'), {}) end)
end)

-- A stand-in for an installed project tool: an executable node_modules/.bin/<name> under dir.
local function install(dir, name)
  local bin = dir .. '/node_modules/.bin/' .. name
  tree({ [bin] = { '#!/bin/sh', 'cat' } })
  vim.uv.fs_chmod(path(bin), tonumber('755', 8))
end

describe('project.project_tool()', function()
  it('is the nearest node_modules/.bin executable, up to /, as in a monorepo', function()
    install('repo', 'prettier')
    tree({ ['repo/packages/web/package.json'] = '{}' })
    expect.equality(ask('project_tool', 'repo/packages/web/a.ts', 'prettier'), path('repo/node_modules/.bin/prettier'))
    install('repo/packages/web', 'prettier')
    expect.equality(
      ask('project_tool', 'repo/packages/web/src/a.ts', 'prettier'),
      path('repo/packages/web/node_modules/.bin/prettier')
    )
  end)

  it('is nil when the tool is not installed, or not executable', function()
    install('app', 'prettier')
    tree({ ['other/node_modules/.bin/prettier'] = 'not executable' })
    expect.equality(ask('project_tool', 'app/a.ts', 'eslint'), vim.NIL)
    expect.equality(ask('project_tool', 'other/a.ts', 'prettier'), vim.NIL)
  end)

  it('remembers the answer until Neovim regains focus', function()
    expect.equality(ask('project_tool', 'app/a.ts', 'prettier'), vim.NIL)
    install('app', 'prettier')
    expect.equality(ask('project_tool', 'app/a.ts', 'prettier'), vim.NIL)
    child.api.nvim_exec_autocmds('FocusGained', {})
    expect.equality(ask('project_tool', 'app/a.ts', 'prettier'), path('app/node_modules/.bin/prettier'))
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
