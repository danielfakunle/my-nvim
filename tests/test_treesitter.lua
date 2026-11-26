local expect = MiniTest.expect
local child = require('tests.helpers').new_config_neovim()

before_each(function() child.setup() end)

teardown(function() child.stop() end)

describe('treesitter', function()
  it('loads every listed parser', function()
    local parsers = child.lua_get(
      "vim.list_extend(vim.deepcopy(require('plugins.treesitter').parsers), require('config.features').parsers())"
    )
    expect.equality(vim.list_contains(parsers, 'python'), true)
    expect.equality(#parsers > 0, true)
    -- From deps/xdg, not just Neovim's bundled copy (lua, markdown, query, vim, vimdoc).
    local installed = child.lua_get("require('nvim-treesitter.config').get_installed('parsers')")
    for _, lang in ipairs(parsers) do
      expect.equality({ lang, vim.list_contains(installed, lang) }, { lang, true })
    end
    for _, lang in ipairs(parsers) do
      local ok = child.lua_get('vim.treesitter.language.add(...) == true', { lang })
      if not ok then error('parser does not load: ' .. lang) end
    end
  end)

  it('turns on highlight, folds and indent for a filetype with a parser', function()
    -- fish: it has every query, and (unlike python) no language server would start.
    child.bo.filetype = 'fish'
    expect.equality(child.lua_get('vim.treesitter.highlighter.active[vim.api.nvim_get_current_buf()] ~= nil'), true)
    expect.equality(child.wo.foldmethod, 'expr')
    expect.equality(child.wo.foldexpr, 'v:lua.vim.treesitter.foldexpr()')
    expect.equality(child.bo.indentexpr, "v:lua.require'nvim-treesitter'.indentexpr()")
  end)

  it('gives a buffer whose filetype was set while hidden its folds when shown', function()
    local buf = child.lua([[
      local buf = vim.fn.bufadd(vim.fn.tempname() .. '.fish')
      vim.fn.bufload(buf)
      vim.bo[buf].filetype = 'fish'
      return buf
    ]])
    child.cmd('tabnew | buffer ' .. buf)
    expect.equality(child.wo.foldmethod, 'expr')
    expect.equality(child.wo.foldexpr, 'v:lua.vim.treesitter.foldexpr()')
  end)

  it('leaves filetypes without a parser alone', function()
    child.bo.filetype = 'no_such_filetype'
    expect.equality(child.lua_get('vim.treesitter.highlighter.active[vim.api.nvim_get_current_buf()] == nil'), true)
    expect.equality(child.wo.foldmethod, 'indent')
    expect.equality(child.bo.indentexpr, '')
  end)
end)
