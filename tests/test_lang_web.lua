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

before_each(function()
  child.setup()
  tmp = vim.uv.fs_realpath(vim.fs.dirname(vim.fn.tempname())) .. '/lang_web_' .. vim.uv.hrtime()
  vim.fn.mkdir(tmp, 'p')
end)

after_each(function() vim.fn.delete(tmp, 'rf') end)

teardown(function()
  child.stop()
  clean.stop()
end)

-- The root tailwindcss's root_dir picks for a buffer named rel (added, never loaded: no filetype, no LSP), or nil
-- when it declines to attach.
local function tailwind_root(rel)
  return child.lua(
    [[
    local root
    vim.lsp.config.tailwindcss.root_dir(vim.fn.bufadd(...), function(dir) root = dir end)
    return root
  ]],
    { path(rel) }
  )
end

describe('Web feature', function()
  it('declares its servers, formatters, parsers and tools, and does nothing when required', function()
    -- A clean child has no lspconfig on the runtimepath: reading the Declaration mustn't need it.
    clean.setup()
    local declared = clean.lua([[
      local web = require('plugins.lang.web')
      local servers = vim.tbl_keys(web.servers)
      table.sort(servers)
      return {
        servers = servers,
        formatters = web.formatters,
        parsers = web.parsers,
        tools = vim.tbl_map(function(tool) return tool[1] end, web.tools),
        enabled = vim.iter(servers):any(vim.lsp.is_enabled),
        loaded = vim.tbl_filter(
          function(name) return package.loaded[name] ~= nil end,
          { 'plugins.formatting', 'lspconfig', 'lspconfig.util' }
        ),
      }
    ]])
    expect.equality(declared, {
      servers = { 'cssls', 'html', 'tailwindcss' },
      formatters = { css = 'oxfmt_rule', scss = 'oxfmt_rule', less = 'oxfmt_rule', html = 'oxfmt_rule' },
      parsers = { 'css', 'html', 'scss' },
      tools = { 'vscode-css-language-server', 'vscode-html-language-server', 'tailwindcss-language-server' },
      enabled = false,
      loaded = {},
    })
  end)
end)

describe('CSS and HTML', function()
  it('enables cssls and html', function()
    expect.equality(child.lua_get('vim.lsp.is_enabled("cssls")'), true)
    expect.equality(child.lua_get('vim.lsp.is_enabled("html")'), true)
  end)

  it(
    "keeps lspconfig's html init options",
    function()
      expect.equality(
        child.lua_get('vim.lsp.config.html.init_options.embeddedLanguages'),
        { css = true, javascript = true }
      )
    end
  )

  it('formats css, scss, less and html with the oxfmt/Prettier rule', function()
    for _, ft in ipairs({ 'css', 'scss', 'less', 'html' }) do
      expect.equality(
        { ft, child.lua_get('require("plugins.formatting").registered()[...]', { ft }) },
        { ft, 'oxfmt_rule' }
      )
    end
  end)

  it(
    'shows LSP colour swatches (0.12 default, background style)',
    function() expect.equality(child.lua_get('vim.lsp.document_color.is_enabled()'), true) end
  )
end)

describe('tailwindcss', function()
  it('is enabled', function() expect.equality(child.lua_get('vim.lsp.is_enabled("tailwindcss")'), true) end)

  it('leaves out markdown, keeps mdx and the rest', function()
    local fts = child.lua_get('vim.lsp.config.tailwindcss.filetypes')
    expect.equality(vim.tbl_contains(fts, 'markdown'), false)
    for _, ft in ipairs({ 'mdx', 'html', 'css', 'typescriptreact', 'vue', 'svelte', 'astro' }) do
      expect.equality({ ft, vim.tbl_contains(fts, ft) }, { ft, true })
    end
  end)

  it("adds the class functions and keeps lspconfig's settings and capabilities", function()
    local settings = child.lua_get('vim.lsp.config.tailwindcss.settings.tailwindCSS')
    expect.equality(settings.classFunctions, { 'cn', 'clsx', 'cva', 'tw', 'twMerge', 'cx' })
    expect.equality(settings.validate, true)
    expect.equality(settings.experimental, nil)
    expect.equality(
      child.lua_get('vim.lsp.config.tailwindcss.capabilities.workspace.didChangeWatchedFiles.dynamicRegistration'),
      true
    )
  end)

  it('roots at a Tailwind or PostCSS config', function()
    tree({ ['app/tailwind.config.ts'] = 'export default {}' })
    expect.equality(tailwind_root('app/src/index.html'), path('app'))
    tree({ ['site/postcss.config.mjs'] = 'export default {}' })
    expect.equality(tailwind_root('site/a.css'), path('site'))
  end)

  it('roots at the nearest package.json that lists Tailwind', function()
    tree({ ['app/package.json'] = vim.json.encode({ devDependencies = { ['@tailwindcss/vite'] = '^4' } }) })
    expect.equality(tailwind_root('app/src/App.tsx'), path('app'))
  end)

  it("falls back to the monorepo root for a package that doesn't list Tailwind", function()
    for _, marker in ipairs({ 'pnpm-workspace.yaml', 'turbo.json', 'nx.json' }) do
      local repo = 'repo_' .. vim.uv.hrtime()
      tree({ [repo .. '/' .. marker] = '{}', [repo .. '/packages/ui/package.json'] = '{}' })
      expect.equality({ marker, tailwind_root(repo .. '/packages/ui/a.tsx') }, { marker, path(repo) })
    end
    tree({
      ['ws/package.json'] = vim.json.encode({ workspaces = { 'packages/*' } }),
      ['ws/packages/ui/package.json'] = '{}',
    })
    expect.equality(tailwind_root('ws/packages/ui/a.tsx'), path('ws'))
  end)

  it('prefers a Tailwind package to the monorepo root', function()
    tree({
      ['repo/pnpm-workspace.yaml'] = 'packages: []',
      ['repo/packages/web/package.json'] = vim.json.encode({ dependencies = { tailwindcss = '^4' } }),
    })
    expect.equality(tailwind_root('repo/packages/web/a.tsx'), path('repo/packages/web'))
  end)

  it('never starts in a repo that is neither Tailwind nor a JS monorepo', function()
    tree({ ['repo/.git/HEAD'] = 'ref: refs/heads/main', ['repo/package.json'] = '{}' })
    expect.equality(tailwind_root('repo/index.html'), vim.NIL)
    expect.equality(tailwind_root('nothing/a.css'), vim.NIL)
  end)

  it('looks for the monorepo root no higher than the git repo', function()
    -- A stray workspace marker above the repo, as in ~/Developer.
    tree({ ['turbo.json'] = '{}', ['repo/.git/HEAD'] = 'ref: refs/heads/main', ['repo/package.json'] = '{}' })
    expect.equality(tailwind_root('repo/index.html'), vim.NIL)
  end)

  it('counts only a top-level "workspaces" field', function()
    tree({ ['app/.git/HEAD'] = 'x', ['app/package.json'] = vim.json.encode({ config = { workspaces = {} } }) })
    expect.equality(tailwind_root('app/a.tsx'), vim.NIL)
  end)
end)
