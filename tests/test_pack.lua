local expect = MiniTest.expect
local helpers = require('tests.helpers')
local child = helpers.new_clean_neovim()
local config = helpers.new_config_neovim()

teardown(function()
  child.stop()
  config.stop()
end)

describe('pack', function()
  before_each(function() child.setup() end)

  it('installs plugins without asking for confirmation', function()
    -- Record each vim.pack.add() call's options, then source the config.
    child.lua([[
      _G.add_opts = {}
      local add = vim.pack.add
      vim.pack.add = function(specs, opts)
        table.insert(_G.add_opts, opts or vim.NIL)
        return add(specs, opts)
      end
    ]])
    child.cmd('luafile nvim/init.lua')

    local calls = child.lua_get('_G.add_opts')
    expect.equality(#calls > 0, true)
    for _, opts in ipairs(calls) do
      expect.equality(type(opts), 'table')
      expect.equality(opts.confirm, false)
    end
  end)
end)

describe('PackChanged', function()
  before_each(function()
    config.setup()
    config.lua([[
      _G.updates = 0
      vim.api.nvim_create_user_command('TSUpdate', function() _G.updates = _G.updates + 1 end, { force = true })
    ]])
  end)

  local function fire(name, kind)
    config.api.nvim_exec_autocmds(
      'PackChanged',
      { data = { kind = kind, spec = { name = name }, path = '', active = true } }
    )
    return config.lua_get('_G.updates')
  end

  it('rebuilds the parsers when nvim-treesitter is installed or updated, not deleted', function()
    expect.equality(fire('nvim-treesitter', 'install'), 1)
    expect.equality(fire('nvim-treesitter', 'update'), 2)
    expect.equality(fire('nvim-treesitter', 'delete'), 2)
    expect.equality(fire('mini.nvim', 'update'), 2)
  end)
end)

describe('pack commands', function()
  before_each(function()
    config.setup()
    -- Replace the vim.pack functions with recorders so no command touches the network or the disk.
    config.lua([[
      _G.calls = {}
      for _, fn in ipairs({ 'update', 'del' }) do
        vim.pack[fn] = function(names, opts) table.insert(_G.calls, { fn = fn, names = names, opts = opts }) end
      end
    ]])
  end)

  local function calls() return config.lua_get('_G.calls') end

  it('updates every plugin, or the named ones', function()
    config.cmd('PackUpdate')
    config.cmd('PackUpdate mini.nvim')
    expect.equality(calls(), { { fn = 'update' }, { fn = 'update', names = { 'mini.nvim' } } })
  end)

  it('completes plugin names for PackUpdate', function()
    expect.equality(config.fn.getcompletion('PackUpdate mi', 'cmdline'), { 'mini.nvim' })
    expect.equality(config.fn.getcompletion('PackUpdate zz', 'cmdline'), {})
  end)

  it('reviews installed plugins offline', function()
    config.cmd('PackStatus')
    expect.equality(calls(), { { fn = 'update', opts = { offline = true } } })
  end)

  it('syncs plugins to the lockfile', function()
    config.cmd('PackSync')
    expect.equality(calls(), { { fn = 'update', opts = { target = 'lockfile' } } })
  end)

  it('deletes only plugins no longer in the config', function()
    config.lua([[
      vim.pack.get = function()
        return {
          { spec = { name = 'kept' }, active = true },
          { spec = { name = 'old1' }, active = false },
          { spec = { name = 'old2' }, active = false },
        }
      end
    ]])
    config.cmd('PackClean')
    expect.equality(calls(), { { fn = 'del', names = { 'old1', 'old2' } } })
  end)

  it('says so when there is nothing to clean', function()
    config.cmd('PackClean')
    expect.equality(calls(), {})
    expect.equality(config.cmd_capture('messages'), 'vim.pack: nothing to clean')
  end)
end)
