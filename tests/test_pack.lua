local expect = MiniTest.expect
local child = require('tests.helpers').new_clean_neovim()

before_each(function() child.setup() end)

teardown(function() child.stop() end)

describe('pack', function()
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
