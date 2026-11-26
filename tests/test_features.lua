local expect = MiniTest.expect
local child = require('tests.helpers').new_clean_neovim()

before_each(function() child.setup() end)

teardown(function() child.stop() end)

-- Run the Feature list's setup over fake modules: an old-style one and a Feature, with nvim-treesitter and the
-- formatting module replaced by recorders. Returns what happened, in order.
local function setup_fakes()
  return child.lua([[
    local calls = {}
    package.loaded['nvim-treesitter'] = { install = function(parsers) table.insert(calls, { 'install', parsers }) end }
    package.loaded['plugins.formatting'] = {
      register = function(by_ft) table.insert(calls, { 'register', by_ft }) end,
    }
    package.preload['fake.old'] = function() table.insert(calls, { 'old-style module runs' }) end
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
    features.modules = { 'fake.old', 'fake.feature' }
    features.old_style = { ['fake.old'] = true }
    features.setup()
    return calls
  ]])
end

describe('feature list', function()
  it(
    'installs every declared parser, runs old-style modules, and applies a Declaration before its setup',
    function()
      expect.equality(setup_fakes(), {
        { 'install', { 'fakelang' } },
        { 'old-style module runs' },
        { 'register', { fakeft = { 'fakefmt' } } },
        { 'setup', true, true, { 'fake-ls' } },
      })
    end
  )

  it('reads Declarations without running old-style modules or needing plugins', function()
    local result = child.lua([[
      package.preload['fake.old'] = function() error('old-style module ran') end
      package.preload['fake.a'] = function() return { parsers = { 'a', 'shared' } } end
      package.preload['fake.b'] = function() return { parsers = { 'shared', 'b' }, setup = function() end } end
      local features = require('config.features')
      features.modules = { 'fake.a', 'fake.old', 'fake.b' }
      features.old_style = { ['fake.old'] = true }
      local list = vim.tbl_map(function(entry) return { entry.module, entry.feature ~= nil } end, features.list())
      return { list = list, parsers = features.parsers() }
    ]])
    expect.equality(result, {
      list = { { 'fake.a', true }, { 'fake.old', false }, { 'fake.b', true } },
      parsers = { 'a', 'shared', 'b' },
    })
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
        if entry.feature then
          assert(type(entry.feature) == 'table', entry.module)
          assert(entry.feature.setup == nil or type(entry.feature.setup) == 'function', entry.module)
          modules[entry.module] = true
        end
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
    }) do
      expect.equality({ module, result.modules[module] }, { module, true })
    end
    -- The treesitter Feature's own parsers, readable without its setup.
    for _, lang in ipairs({ 'diff', 'gitcommit', 'query', 'vimdoc' }) do
      expect.equality({ lang, vim.list_contains(result.parsers, lang) }, { lang, true })
    end
  end)
end)
