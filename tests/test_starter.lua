local expect = MiniTest.expect
local helpers = require('tests.helpers')
local child = helpers.new_config_neovim()

before_each(function() child.setup() end)

teardown(function() child.stop() end)

-- The config is sourced after the child's VimEnter, so fire mini.starter's own.
local function enter() child.cmd('doautocmd MiniStarter VimEnter') end

describe('starter', function()
  it('opens when Neovim starts with nothing to show', function()
    enter()
    expect.equality(child.bo.filetype, 'ministarter')
    expect.equality(child.v.errmsg, '')
  end)

  it('stays out of the way when there is something to show', function()
    child.api.nvim_buf_set_lines(0, 0, -1, true, { 'piped in' })
    enter()
    expect.equality(child.bo.filetype, '')
  end)

  it('runs the keymap of each item with one key', function()
    local items = {
      f = { ' ff', 'Find Files (Root Dir)' },
      g = { ' sg', 'Grep (Root Dir)' },
      r = { ' fr', 'Recent (Root Dir)' },
      e = { ' eE', 'Explorer (cwd)' },
      n = { ' fn', 'New File' },
      s = { ' qs', 'Restore Session' },
      l = { ' ql', 'Restore Last Session' },
      c = { ' fc', 'Find Config File' },
      q = { ' qq', 'Quit All' },
    }
    expect.equality(child.lua_get('#MiniStarter.config.items'), vim.tbl_count(items))

    -- Check each keymap is the real one, then replace it with a recorder.
    child.lua('_G.calls = {}')
    for _, map in pairs(items) do
      expect.equality(helpers.desc(child, 'n', map[1]), map[2])
      child.lua('local lhs = ...; vim.keymap.set("n", lhs, function() table.insert(_G.calls, lhs) end)', { map[1] })
    end

    enter()
    -- The start screen stays open, as after a cancelled picker, so this also needs the query cleared each time.
    for key, map in pairs(items) do
      child.lua('_G.calls = {}')
      child.type_keys(key)
      expect.equality({ key, helpers.calls(child) }, { key, { map[1] } })
    end
  end)
end)
