local expect = MiniTest.expect
local child = require('tests.helpers').new_clean_neovim()

before_each(function() child.setup() end)

teardown(function() child.stop() end)

-- Run the Feature list's setup over fake Features, with nvim-treesitter and the formatting module replaced by
-- recorders. Returns what happened, in order.
local function setup_fakes()
  return child.lua([[
    local calls = {}
    package.loaded['nvim-treesitter'] = { install = function(parsers) table.insert(calls, { 'install', parsers }) end }
    package.loaded['plugins.formatting'] = {
      register = function(by_ft) table.insert(calls, { 'register', by_ft }) end,
    }
    package.preload['fake.none'] = function() return {} end
    package.preload['fake.feature'] = function()
      return {
        servers = { fake_ls = { cmd = { 'fake-ls' } }, other_ls = {} },
        formatters = { fakeft = { 'fakefmt' } },
        parsers = { 'fakelang' },
        setup = function()
          table.insert(calls, {
            'setup',
            vim.lsp.is_enabled('fake_ls'),
            vim.lsp.is_enabled('other_ls'),
            vim.lsp.config.fake_ls.cmd,
          })
        end,
      }
    end

    local features = require('config.features')
    features.modules = { 'fake.none', 'fake.feature' }
    features.setup()
    return calls
  ]])
end

-- Who declares each entry of a Declaration field, across the Feature list: { [entry] = { owner, ... } }. A list
-- field's entries are its items, each owner a module name; a map field's are its keys, each owner { module, value }.
local function owners(field)
  return child.lua(
    [[
    local owners = {}
    for _, entry in ipairs(require('config.features').list()) do
      local declared = entry.feature[...] or {}
      for key, value in pairs(declared) do
        local owner = { entry.module, value }
        if vim.islist(declared) then key, owner = value, entry.module end
        owners[key] = owners[key] or {}
        table.insert(owners[key], owner)
      end
    end
    return owners
  ]],
    { field }
  )
end

describe('feature list', function()
  it(
    'installs every declared parser, and applies each Declaration before its setup',
    function()
      expect.equality(setup_fakes(), {
        { 'install', { 'fakelang' } },
        { 'register', { fakeft = { 'fakefmt' } } },
        { 'setup', true, true, { 'fake-ls' } },
      })
    end
  )

  it('reads Declarations without running a setup or needing plugins', function()
    local result = child.lua([[
      package.preload['fake.a'] = function() return { parsers = { 'a', 'shared' } } end
      package.preload['fake.b'] = function()
        return { parsers = { 'shared', 'b' }, setup = function() error('setup ran') end }
      end
      local features = require('config.features')
      features.modules = { 'fake.a', 'fake.b' }
      local list = vim.tbl_map(function(entry) return { entry.module, entry.feature.parsers } end, features.list())
      return { list = list, parsers = features.parsers() }
    ]])
    expect.equality(result, {
      list = { { 'fake.a', { 'a', 'shared' } }, { 'fake.b', { 'shared', 'b' } } },
      parsers = { 'a', 'shared', 'b' },
    })
  end)

  it('collects every declared clue group label, without running a setup', function()
    local clues = child.lua([[
      package.preload['fake.a'] = function() return { clues = { ['<Leader>a'] = 'a things', gs = 'surround' } } end
      package.preload['fake.b'] = function()
        return { clues = { ['<Leader>b'] = 'b things' }, setup = function() error('setup ran') end }
      end
      package.preload['fake.none'] = function() return {} end
      local features = require('config.features')
      features.modules = { 'fake.a', 'fake.none', 'fake.b' }
      return features.clues()
    ]])
    expect.equality(clues, { ['<Leader>a'] = 'a things', ['<Leader>b'] = 'b things', gs = 'surround' })
  end)

  -- Labels shared by several Features sit with one owner: <leader>c with the LSP (most code keys are its
  -- buffer-local maps), <leader>s and <leader>b and <leader>f with snacks_core (its pickers), <leader>u with ui (its
  -- toggles), <leader>q with sessions. Core keymaps (config/keymaps.lua) aren't a Feature, so ui, which owns
  -- mini.clue, labels their own prefixes (<leader><Tab>, <leader>x).
  it(
    'has each clue group label declared by the one Feature that owns its prefix',
    function()
      expect.equality(owners('clues'), {
        ['<Leader><Tab>'] = { { 'plugins.ui', 'tabs' } },
        ['<Leader>a'] = { { 'plugins.sidekick', 'ai' } },
        ['<Leader>b'] = { { 'plugins.snacks_core', 'buffer' } },
        ['<Leader>c'] = { { 'plugins.lsp', 'code' } },
        ['<Leader>e'] = { { 'plugins.editing', 'explorer' } },
        ['<Leader>f'] = { { 'plugins.snacks_core', 'file/find' } },
        ['<Leader>g'] = { { 'plugins.git', 'git' } },
        ['<Leader>gh'] = { { 'plugins.git', 'hunks' } },
        ['<Leader>q'] = { { 'plugins.sessions', 'quit/session' } },
        ['<Leader>s'] = { { 'plugins.snacks_core', 'search' } },
        ['<Leader>u'] = { { 'plugins.ui', 'ui' } },
        ['<Leader>x'] = { { 'plugins.ui', 'diagnostics/quickfix' } },
        gs = { { 'plugins.editing', 'surround' } },
      })
    end
  )

  it('has each parser declared by the one Feature that owns it, treesitter only those no language owns', function()
    local function own(module, langs, into)
      for _, lang in ipairs(langs) do
        into[lang] = { module }
      end
      return into
    end
    -- The 29 parsers the old list in plugins/treesitter.lua installed: the installed set is unchanged.
    local expected = {}
    own('plugins.treesitter', {
      'diff',
      'git_config',
      'git_rebase',
      'gitcommit',
      'gitignore',
      'printf',
      'query',
      'regex',
      'vim',
      'vimdoc',
    }, expected)
    own('plugins.lang.python', { 'python' }, expected)
    own('plugins.lang.shell', { 'bash', 'fish' }, expected)
    own('plugins.lang.typescript', { 'javascript', 'jsdoc', 'tsx', 'typescript' }, expected)
    own('plugins.lang.json', { 'json', 'json5' }, expected)
    own('plugins.lang.yaml', { 'yaml' }, expected)
    own('plugins.lang.toml', { 'toml' }, expected)
    own('plugins.lang.web', { 'css', 'html', 'scss' }, expected)
    own('plugins.lang.markdown', { 'markdown', 'markdown_inline' }, expected)
    own('plugins.lang.lua', { 'lua', 'luadoc', 'luap' }, expected)
    expect.equality(vim.tbl_count(expected), 29)
    expect.equality(owners('parsers'), expected)
  end)

  it('requires every Feature without running it or loading a plugin', function()
    -- A clean child has no plugin on the runtimepath, so a Feature requiring one fails here.
    local result = child.lua([[
      local function state()
        local maps = 0
        for _, mode in ipairs({ 'n', 'x', 'o', 'i', 'c', 't' }) do
          maps = maps + #vim.api.nvim_get_keymap(mode)
        end
        return { maps = maps, autocmds = #vim.api.nvim_get_autocmds({}) }
      end
      local before, loaded = state(), vim.tbl_keys(package.loaded)
      local features = require('config.features')
      local list = features.list()

      local modules = {}
      for _, entry in ipairs(list) do
        assert(type(entry.feature) == 'table', entry.module)
        assert(entry.feature.setup == nil or type(entry.feature.setup) == 'function', entry.module)
        modules[entry.module] = true
      end
      local new = vim.tbl_filter(function(name)
        return not vim.list_contains(loaded, name) and not name:find('^config%.') and not name:find('^plugins%.')
          and not name:find('^util%.')
      end, vim.tbl_keys(package.loaded))
      return { unchanged = vim.deep_equal(before, state()), new_modules = new, modules = modules, parsers = features.parsers() }
    ]])
    expect.equality(result.unchanged, true)
    expect.equality(result.new_modules, {})
    -- The Features with no language (the rest are the Language features).
    for _, module in ipairs({
      'plugins.snacks_core',
      'plugins.editing',
      'plugins.treesitter',
      'plugins.textobjects',
      'plugins.ui',
      'plugins.git',
      'plugins.comments',
      'plugins.lsp',
      'plugins.completion',
      'plugins.formatting',
      'plugins.sidekick',
      'plugins.sessions',
      'plugins.starter',
    }) do
      expect.equality({ module, result.modules[module] }, { module, true })
    end
    -- The treesitter Feature's own parsers, readable without its setup.
    for _, lang in ipairs({ 'diff', 'gitcommit', 'query', 'vimdoc' }) do
      expect.equality({ lang, vim.list_contains(result.parsers, lang) }, { lang, true })
    end
  end)
end)
