local expect = MiniTest.expect
local child = require('tests.helpers').new_clean_neovim()

-- ui2 attaches only when a UI is (the test child has none), so record the enable() call instead.
local function source_config_recording_ui2()
  child.lua([[
    _G.ui2_calls = {}
    package.loaded['vim._core.ui2'] = {
      enable = function(...)
        table.insert(_G.ui2_calls, { args = { ... }, options_loaded = package.loaded['config.options'] ~= nil })
      end,
    }
  ]])
  child.cmd('luafile nvim/init.lua')
end

before_each(function() child.setup() end)

teardown(function() child.stop() end)

describe('ui2', function()
  it('is enabled once, with the defaults, before any other config loads', function()
    source_config_recording_ui2()
    expect.equality(child.lua_get('_G.ui2_calls'), { { args = {}, options_loaded = false } })
  end)

  it(
    'is the real 0.12 module',
    function() expect.equality(child.lua_get("type(require('vim._core.ui2').enable)"), 'function') end
  )
end)
