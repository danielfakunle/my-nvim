local expect = MiniTest.expect
local child = require('tests.helpers').new_config_neovim()

before_each(function() child.setup() end)

teardown(function() child.stop() end)

local function desc(mode, lhs)
  return child.lua('local lhs, mode = ...; return vim.fn.maparg(lhs, mode, false, true).desc', { lhs, mode })
end

-- Register an in-process 'upper' formatter for the 'text' filetype (so no external tool and no LSP is involved),
-- then edit a temp text file holding `lines`.
local function edit_text(lines)
  child.lua([[
    local conform = require('conform')
    conform.formatters.upper = {
      format = function(_, _, input, callback) callback(nil, vim.tbl_map(string.upper, input)) end,
    }
    conform.formatters_by_ft.text = { 'upper' }
  ]])
  local file = child.fn.tempname() .. '.txt'
  child.fn.writefile(lines, file)
  child.cmd('edit ' .. file)
  return file
end

local function buf_lines() return child.api.nvim_buf_get_lines(0, 0, -1, false) end

describe('conform', function()
  it(
    'formats synchronously, within 3000 ms, falling back to the LSP',
    function()
      expect.equality(child.lua_get('require("conform").default_format_opts'), {
        timeout_ms = 3000,
        async = false,
        quiet = false,
        lsp_format = 'fallback',
      })
    end
  )

  it(
    'registers no filetype formatters of its own: language features add theirs',
    function() expect.equality(child.lua_get('require("conform").formatters_by_ft'), {}) end
  )

  it(
    'ignores errors in injected languages',
    function()
      expect.equality(child.lua_get('require("conform").formatters.injected'), { options = { ignore_errors = true } })
    end
  )

  it(
    'formats with gq through conform',
    function() expect.equality(child.bo.formatexpr, "v:lua.require'conform'.formatexpr()") end
  )
end)

describe('format on save', function()
  it('formats before the file is written', function()
    local file = edit_text({ 'hello' })
    child.cmd('write')
    expect.equality(child.fn.readfile(file), { 'HELLO' })
  end)

  it('skips formatting when autoformat is off globally', function()
    local file = edit_text({ 'hello' })
    child.g.autoformat = false
    child.cmd('write')
    expect.equality(child.fn.readfile(file), { 'hello' })
  end)

  it('lets the buffer switch override the global one', function()
    local file = edit_text({ 'hello' })
    child.g.autoformat = false
    child.b.autoformat = true
    child.cmd('write')
    expect.equality(child.fn.readfile(file), { 'HELLO' })

    child.g.autoformat = true
    child.b.autoformat = false
    child.api.nvim_buf_set_lines(0, 0, -1, false, { 'again' })
    child.cmd('write')
    expect.equality(child.fn.readfile(file), { 'again' })
  end)
end)

describe('toggles', function()
  it('maps <leader>uf and <leader>uF', function()
    expect.equality(desc('n', '<Space>uf'), 'Toggle Auto Format (Global)')
    expect.equality(desc('n', '<Space>uF'), 'Toggle Auto Format (Buffer)')
  end)

  it('turns autoformat off and on globally, clearing the buffer override', function()
    edit_text({ 'hello' })
    child.b.autoformat = true
    child.type_keys(' uf')
    expect.equality({ child.g.autoformat, child.b.autoformat }, { false, vim.NIL })
    child.type_keys(' uf')
    expect.equality({ child.g.autoformat, child.b.autoformat }, { true, vim.NIL })
  end)

  it('turns autoformat off and on for the buffer only', function()
    edit_text({ 'hello' })
    child.type_keys(' uF')
    expect.equality({ child.g.autoformat, child.b.autoformat }, { vim.NIL, false })
    child.type_keys(' uF')
    expect.equality({ child.g.autoformat, child.b.autoformat }, { vim.NIL, true })
  end)

  it('starts the buffer toggle from the global state', function()
    edit_text({ 'hello' })
    child.g.autoformat = false
    child.type_keys(' uF')
    expect.equality(child.b.autoformat, true)
  end)
end)

describe('format keys', function()
  it('maps <leader>cf and <leader>cF in normal and visual mode', function()
    for _, mode in ipairs({ 'n', 'x' }) do
      expect.equality(desc(mode, '<Space>cf'), 'Format')
      expect.equality(desc(mode, '<Space>cF'), 'Format Injected Langs')
    end
  end)

  it('formats with <leader>cf even when autoformat is off', function()
    edit_text({ 'hello', 'world' })
    child.g.autoformat = false
    child.type_keys(' cf')
    expect.equality(buf_lines(), { 'HELLO', 'WORLD' })
  end)

  it('formats only the selection with <leader>cf in visual mode', function()
    -- An unchanged line between them: conform applies whole diff hunks, and adjacent changed lines form one.
    edit_text({ 'hello', '-', 'world' })
    child.type_keys('V', ' cf')
    expect.equality(buf_lines(), { 'HELLO', '-', 'world' })
  end)

  it('formats injected languages with <leader>cF', function()
    child.lua([[
      _G.calls = {}
      require('conform').format = function(opts) table.insert(_G.calls, opts) end
    ]])
    child.type_keys(' cF')
    expect.equality(child.lua_get('_G.calls'), { { formatters = { 'injected' }, timeout_ms = 3000 } })
  end)
end)
