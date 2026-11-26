local expect = MiniTest.expect
local helpers = require('tests.helpers')
local child = helpers.new_config_neovim()
local clean = helpers.new_clean_neovim()

-- Projects in a fresh temp dir, built per test from { [relative path] = lines }.
local tmp

local function path(rel) return tmp .. '/' .. rel end

local function tree(files)
  for rel, lines in pairs(files) do
    vim.fn.mkdir(vim.fs.dirname(path(rel)), 'p')
    vim.fn.writefile(type(lines) == 'table' and lines or { lines }, path(rel))
  end
end

-- A project at dir (lockfile, so it's lspconfig's root) on TypeScript `version`, with a stand-in
-- node_modules/.bin/tsc that reports it (lspconfig runs `tsc --version` to check for --lsp support).
local function project(dir, version)
  tree({
    [dir .. '/package-lock.json'] = '{}',
    [dir .. '/node_modules/typescript/package.json'] = vim.json.encode({ version = version }),
    [dir .. '/node_modules/.bin/tsc'] = { '#!/bin/sh', 'echo "Version ' .. version .. '"' },
  })
  vim.uv.fs_chmod(path(dir .. '/node_modules/.bin/tsc'), tonumber('755', 8))
end

before_each(function()
  child.setup()
  tmp = vim.uv.fs_realpath(vim.fs.dirname(vim.fn.tempname())) .. '/lang_ts_' .. vim.uv.hrtime()
  vim.fn.mkdir(tmp, 'p')
end)

after_each(function() vim.fn.delete(tmp, 'rf') end)

teardown(function()
  child.stop()
  clean.stop()
end)

-- The root a server's root_dir picks for a buffer named rel (added, never loaded: no filetype, no LSP), or nil
-- when it declines to attach.
local function root_for(server, rel)
  return child.lua(
    [[
    local server, file = ...
    local root
    vim.lsp.config[server].root_dir(vim.fn.bufadd(file), function(dir) root = dir end)
    return root
  ]],
    { server, path(rel) }
  )
end

local inlay_hints = {
  parameterNames = { enabled = 'literals', suppressWhenArgumentMatchesName = true },
  parameterTypes = { enabled = true },
  variableTypes = { enabled = false },
  propertyDeclarationTypes = { enabled = true },
  functionLikeReturnTypes = { enabled = false },
  enumMemberValues = { enabled = true },
}

describe('TS/JS feature', function()
  it('declares its servers, formatters, parsers and tools, and does nothing when required', function()
    -- A clean child has no lspconfig on the runtimepath: reading the Declaration mustn't need it.
    clean.setup()
    local declared = clean.lua([[
      local typescript = require('plugins.lang.typescript')
      local servers = vim.tbl_keys(typescript.servers)
      table.sort(servers)
      return {
        servers = servers,
        root_dirs = {
          tsc = type(typescript.servers.tsc.root_dir),
          vtsls = type(typescript.servers.vtsls.root_dir),
        },
        formatters = typescript.formatters,
        parsers = typescript.parsers,
        tools = vim.tbl_map(function(tool) return tool[1] end, typescript.tools),
        enabled = vim.iter(servers):any(vim.lsp.is_enabled),
        loaded = vim.tbl_filter(
          function(name) return package.loaded[name] ~= nil end,
          { 'plugins.formatting', 'util.ts_version', 'lspconfig' }
        ),
      }
    ]])
    expect.equality(declared, {
      servers = { 'eslint', 'oxlint', 'tsc', 'vtsls' },
      root_dirs = { tsc = 'function', vtsls = 'function' },
      formatters = {
        javascript = 'oxfmt_rule',
        javascriptreact = 'oxfmt_rule',
        typescript = 'oxfmt_rule',
        typescriptreact = 'oxfmt_rule',
      },
      parsers = { 'javascript', 'jsdoc', 'tsx', 'typescript' },
      tools = { 'tsc', 'vtsls', 'oxlint', 'vscode-eslint-language-server', 'eslint' },
      enabled = false,
      loaded = {},
    })
  end)
end)

describe('TS/JS servers', function()
  it('enables tsc, vtsls, oxlint and eslint, not the oxfmt server', function()
    for _, server in ipairs({ 'tsc', 'vtsls', 'oxlint', 'eslint' }) do
      expect.equality({ server, child.lua_get('vim.lsp.is_enabled(...)', { server }) }, { server, true })
    end
    expect.equality(child.lua_get('vim.lsp.is_enabled("oxfmt")'), false)
  end)

  it('gives tsc a TypeScript 7 project', function()
    project('app', '7.0.2')
    expect.equality(root_for('tsc', 'app/src/index.ts'), path('app'))
    expect.equality(root_for('vtsls', 'app/src/index.ts'), vim.NIL)
  end)

  it('gives vtsls a project on TypeScript older than 7', function()
    project('old', '5.9.3')
    expect.equality(root_for('tsc', 'old/src/index.ts'), vim.NIL)
    expect.equality(root_for('vtsls', 'old/src/index.ts'), path('old'))
  end)

  it('chooses per file in a monorepo with mixed versions', function()
    project('repo', '7.0.2')
    tree({ ['repo/packages/legacy/node_modules/typescript/package.json'] = vim.json.encode({ version = '6.0.0' }) })
    expect.equality(root_for('tsc', 'repo/packages/web/a.ts'), path('repo'))
    expect.equality(root_for('vtsls', 'repo/packages/web/a.ts'), vim.NIL)
    expect.equality(root_for('tsc', 'repo/packages/legacy/a.ts'), vim.NIL)
    expect.equality(root_for('vtsls', 'repo/packages/legacy/a.ts'), path('repo'))
  end)

  it('gives tsc a project whose TypeScript version is unknown', function()
    project('app', '7.0.2')
    vim.fn.delete(path('app/node_modules/typescript'), 'rf')
    expect.equality(root_for('tsc', 'app/a.js'), path('app'))
    expect.equality(root_for('vtsls', 'app/a.js'), vim.NIL)
  end)

  it(
    'sets the inlay hints on tsc: parameter names for literals, no variable or return types',
    function() expect.equality(child.lua_get('vim.lsp.config.tsc.settings["js/ts"].inlayHints'), inlay_hints) end
  )

  it("sets the same inlay hints on vtsls, and uses the project's TypeScript", function()
    expect.equality(child.lua_get('vim.lsp.config.vtsls.settings.typescript.inlayHints'), inlay_hints)
    expect.equality(child.lua_get('vim.lsp.config.vtsls.settings.javascript.inlayHints'), inlay_hints)
    expect.equality(child.lua_get('vim.lsp.config.vtsls.settings.vtsls.autoUseWorkspaceTsdk'), true)
  end)
end)

describe('oxlint', function()
  it('attaches only where an oxlint config exists', function()
    for _, config in ipairs({ '.oxlintrc.json', '.oxlintrc.jsonc', 'oxlint.config.ts' }) do
      local dir = 'app_' .. vim.uv.hrtime()
      tree({ [dir .. '/' .. config] = '{}' })
      expect.equality({ config, root_for('oxlint', dir .. '/src/a.ts') }, { config, path(dir) })
    end
    tree({ ['plain/package.json'] = vim.json.encode({ devDependencies = { oxlint = '^1' } }) })
    expect.equality(root_for('oxlint', 'plain/a.ts'), vim.NIL)
  end)

  it("prefers the repo's top-level config to a nested one", function()
    tree({ ['repo/.git/HEAD'] = 'ref: refs/heads/main', ['repo/.oxlintrc.json'] = '{}' })
    tree({ ['repo/packages/web/.oxlintrc.json'] = '{}' })
    expect.equality(root_for('oxlint', 'repo/packages/web/a.ts'), path('repo'))
  end)

  it('uses the nearest config when the repo has none at the top', function()
    tree({ ['repo/.git/HEAD'] = 'ref: refs/heads/main', ['repo/packages/web/.oxlintrc.json'] = '{}' })
    expect.equality(root_for('oxlint', 'repo/packages/web/src/a.ts'), path('repo/packages/web'))
  end)

  it(
    'applies every kind of fix',
    function() expect.equality(child.lua_get('vim.lsp.config.oxlint.settings.fixKind'), 'all') end
  )
end)

describe('eslint', function()
  it(
    'attaches only where an ESLint config exists, as lspconfig ships it',
    function() expect.equality(child.lua_get('vim.lsp.config.eslint.workspace_required'), true) end
  )
end)

describe('TS/JS formatting', function()
  it('formats every JS/TS filetype with the oxfmt/Prettier rule', function()
    for _, ft in ipairs({ 'javascript', 'javascriptreact', 'typescript', 'typescriptreact' }) do
      expect.equality(
        { ft, child.lua_get('require("plugins.formatting").registered()[...]', { ft }) },
        { ft, 'oxfmt_rule' }
      )
    end
  end)
end)

describe('TS/JS filetypes', function()
  it('detects every JS/TS extension', function()
    for ext, ft in pairs({
      js = 'javascript',
      mjs = 'javascript',
      cjs = 'javascript',
      jsx = 'javascriptreact',
      ts = 'typescript',
      mts = 'typescript',
      cts = 'typescript',
      tsx = 'typescriptreact',
    }) do
      expect.equality({ ext, child.lua_get('vim.filetype.match({ filename = ... })', { 'a.' .. ext }) }, { ext, ft })
    end
  end)
end)
