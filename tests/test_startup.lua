local expect = MiniTest.expect
local child = require('tests.helpers').new_config_neovim()

local lockfile = 'nvim/nvim-pack-lock.json'

-- A module of each plugin that proves it's on the runtimepath, or { runtime = file } for a plugin with no Lua
-- (data only). Every plugin must be listed here, in config.pack and in the lockfile.
local plugin_modules = {
  ['blink.cmp'] = 'blink.cmp',
  ['catppuccin'] = 'catppuccin',
  ['conform.nvim'] = 'conform',
  ['friendly-snippets'] = { runtime = 'snippets/lua/lua.json' },
  ['gitsigns.nvim'] = 'gitsigns',
  ['lazydev.nvim'] = 'lazydev',
  ['mini.nvim'] = 'mini.bracketed',
  ['nvim-lspconfig'] = 'lspconfig.util',
  ['nvim-treesitter'] = 'nvim-treesitter',
  ['nvim-treesitter-textobjects'] = 'nvim-treesitter-textobjects',
  ['render-markdown.nvim'] = 'render-markdown',
  ['SchemaStore.nvim'] = 'schemastore',
  ['sidekick.nvim'] = 'sidekick',
  ['snacks.nvim'] = 'snacks',
  ['ts-comments.nvim'] = 'ts-comments',
}

before_each(function() child.setup() end)

teardown(function() child.stop() end)

describe('startup', function()
  -- ui2 doesn't attach without a UI, but it keeps :messages history when it does, so this check holds either way.
  it('raises no errors and leaves no messages', function()
    expect.equality(child.v.errmsg, '')
    expect.equality(child.cmd_capture('messages'), '')
  end)

  it("uses the catppuccin plugin, transparent, with the flavour following 'background'", function()
    for background, flavour in pairs({ light = 'latte', dark = 'mocha' }) do
      child.o.background = background
      expect.equality(child.g.colors_name, 'catppuccin-' .. flavour)
      expect.equality(child.lua_get([[require('catppuccin').flavour]]), flavour)
      expect.equality(child.lua_get([[vim.api.nvim_get_hl(0, { name = 'Normal' }).bg == nil]]), true)
    end
  end)

  it('lists the same plugins here, in config.pack and in the lockfile', function()
    -- vim.pack names a plugin after its repository, unless the spec names it.
    local packed = child.lua_get([[vim.tbl_map(function(spec)
      if type(spec) == 'string' then spec = { src = spec } end
      return spec.name or spec.src:gsub('%.git$', ''):match('[^/]+$')
    end, require('config.pack').specs)]])
    table.sort(packed)
    local listed = vim.tbl_keys(plugin_modules)
    table.sort(listed)
    local locked = vim.tbl_keys(vim.json.decode(table.concat(vim.fn.readfile(lockfile), '\n')).plugins)
    table.sort(locked)

    expect.equality(packed, listed)
    expect.equality(packed, locked)
  end)

  it('activates every plugin at its locked revision', function()
    local locked = vim.json.decode(table.concat(vim.fn.readfile(lockfile), '\n')).plugins
    local packs = child.lua_get('vim.pack.get()')

    local names = {}
    for _, pack in ipairs(packs) do
      names[#names + 1] = pack.spec.name
      expect.equality(pack.active, true)
      expect.equality(pack.rev, locked[pack.spec.name].rev)
    end
    table.sort(names)

    local locked_names = vim.tbl_keys(locked)
    table.sort(locked_names)
    expect.equality(names, locked_names)
  end)

  it('can require every plugin', function()
    local names = vim.tbl_map(function(pack) return pack.spec.name end, child.lua_get('vim.pack.get()'))
    table.sort(names)
    local listed = vim.tbl_keys(plugin_modules)
    table.sort(listed)
    expect.equality(names, listed)

    for name, module in pairs(plugin_modules) do
      if type(module) == 'table' then
        expect.equality({ name, #child.api.nvim_get_runtime_file(module.runtime, true) > 0 }, { name, true })
      else
        expect.equality({ name, child.lua_get('pcall(require, ...)', { module }) }, { name, true })
      end
    end
  end)

  it('leaves the lockfile unchanged', function()
    -- Against the lockfile from before any test child sourced the config (scripts/test_init.lua).
    expect.equality(vim.fn.readfile(lockfile), vim.g.lockfile_at_start)
  end)
end)
