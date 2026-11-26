local expect = MiniTest.expect
local child = require('tests.helpers').new_config_neovim()

before_each(function() child.setup() end)

teardown(function() child.stop() end)

local function desc(mode, lhs)
  return child.lua('local lhs, mode = ...; return vim.fn.maparg(lhs, mode, false, true).desc', { lhs, mode })
end

-- Define an in-process 'upper' formatter and register it for the 'text' filetype (so no external tool and no LSP is
-- involved), then edit a temp text file holding `lines`.
local function edit_text(lines)
  child.lua([[
    require('conform').formatters.upper = {
      format = function(_, _, input, callback) callback(nil, vim.tbl_map(string.upper, input)) end,
    }
    require('plugins.formatting').register({ text = { 'upper' } })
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
        lsp_format = 'fallback',
      })
    end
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

describe('registration', function()
  it('gives conform exactly the registered filetypes', function()
    local got = child.lua([[
      local conform_fts = vim.tbl_keys(require('conform').formatters_by_ft)
      local registered = vim.tbl_keys(require('plugins.formatting').registered())
      table.sort(conform_fts)
      table.sort(registered)
      return { conform_fts, registered }
    ]])
    expect.equality(#got[2] > 0, true)
    expect.equality(got[1], got[2])
  end)

  it('hands conform fixed formatters as they are', function()
    child.lua('require("plugins.formatting").register({ fmt_fixed = { "a", "b" } })')
    expect.equality(child.lua_get('require("plugins.formatting").registered().fmt_fixed'), { 'a', 'b' })
    -- Split into names and options: a mixed list/dict table can't cross RPC.
    expect.equality(child.lua_get('{ unpack(require("conform").formatters_by_ft.fmt_fixed) }'), { 'a', 'b' })
  end)

  -- Servers keep their own formatting capabilities: this is what stops them formatting what conform owns.
  it('never lets an LSP format a registered filetype', function()
    local got = child.lua([[
      local conform, formatting = require('conform'), require('plugins.formatting')
      formatting.register({ fmt_fixed = { 'a' }, fmt_rule = 'oxfmt_rule' })
      local buf, by_ft = vim.fn.bufadd(vim.fn.tempname()), {}
      for ft in pairs(formatting.registered()) do
        local entry = conform.formatters_by_ft[ft]
        if type(entry) == 'function' then entry = entry(buf) end
        by_ft[ft] = entry.lsp_format or 'unset'
      end
      return by_ft
    ]])
    local expected = {}
    for ft in pairs(got) do
      expected[ft] = 'never'
    end
    expect.equality(got.lua ~= nil and got.python ~= nil and got.typescript ~= nil, true)
    expect.equality(got, expected)
  end)

  it("hands conform the oxfmt rule's choice for the buffer", function()
    child.lua('require("plugins.formatting").register({ fmt_rule = "oxfmt_rule" })')
    expect.equality(child.lua_get('require("plugins.formatting").registered().fmt_rule'), 'oxfmt_rule')
    local file = child.fn.tempname() .. '/a.txt'
    child.fn.mkdir(vim.fs.dirname(file), 'p')
    child.cmd('edit ' .. file)
    child.bo.filetype = 'fmt_rule'
    expect.equality(child.lua_get('require("conform").list_formatters_for_buffer(0)'), { 'oxfmt' })
  end)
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

-- ADR-0002: a missing external tool fails quietly. Not even an attached server that can format stands in.
describe('a missing formatter', function()
  it('leaves Python and Lua files unformatted, quietly', function()
    for _, case in ipairs({ { 'py', 'x  =  1' }, { 'lua', 'local  x  =  1' } }) do
      local ext, line = case[1], case[2]
      child.setup()
      child.lua([[
        -- Neither tool is installed. (Not through PATH, which git needs.)
        local conform = require('conform')
        conform.formatters.ruff_format = { command = 'no-such-ruff' }
        conform.formatters.stylua = { command = 'no-such-stylua' }
        _G.notes = {}
        vim.notify = function(msg, level) table.insert(_G.notes, { msg, level }) end
      ]])
      local file = child.fn.tempname() .. '.' .. ext
      child.fn.writefile({ line }, file)
      child.cmd('edit ' .. file)
      child.lua([[
        _G.requests = {}
        local function server(dispatchers)
          local closing = false
          return {
            request = function(method, _, callback)
              table.insert(_G.requests, method)
              local capabilities = { documentFormattingProvider = true, documentRangeFormattingProvider = true }
              local result = method == 'initialize' and { capabilities = capabilities } or vim.NIL
              if method == 'textDocument/formatting' then result = {} end
              callback(nil, result)
              return true, #_G.requests
            end,
            notify = function(method)
              if method == 'exit' then dispatchers.on_exit(0, 15) end
              return true
            end,
            is_closing = function() return closing end,
            terminate = function() closing = true end,
          }
        end
        vim.lsp.start({ name = 'fake', cmd = server, root_dir = vim.fn.getcwd() })
        assert(vim.wait(1000, function() return #vim.lsp.get_clients({ bufnr = 0, name = 'fake' }) > 0 end))
      ]])
      child.type_keys(' cf')
      child.cmd('write')
      child.lua('vim.wait(50)')
      local formatted = vim.tbl_contains(child.lua_get('_G.requests'), 'textDocument/formatting')
      expect.equality(
        { ext, formatted, child.fn.readfile(file), child.lua_get('_G.notes') },
        { ext, false, { line }, {} }
      )
    end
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
    expect.equality(child.lua_get('_G.calls'), { { formatters = { 'injected' } } })
  end)
end)

-- The oxfmt rule, through formatting.formatters_for(). Projects in a fresh temp dir, built per test from
-- { [relative path] = lines }.
describe('oxfmt rule', function()
  local tmp

  local function path(rel) return tmp .. '/' .. rel end

  local function tree(files)
    for rel, lines in pairs(files) do
      vim.fn.mkdir(vim.fs.dirname(path(rel)), 'p')
      vim.fn.writefile(type(lines) == 'table' and lines or { lines }, path(rel))
    end
  end

  -- A stand-in for a project's installed Prettier: an executable node_modules/.bin/prettier under dir.
  local function install_prettier(dir)
    tree({ [dir .. '/node_modules/.bin/prettier'] = { '#!/bin/sh', 'cat' } })
    vim.uv.fs_chmod(path(dir .. '/node_modules/.bin/prettier'), tonumber('755', 8))
  end

  before_each(function()
    tmp = vim.uv.fs_realpath(vim.fs.dirname(vim.fn.tempname())) .. '/oxfmt_rule_' .. vim.uv.hrtime()
    vim.fn.mkdir(tmp, 'p')
    child.lua([[
      _G.notes = {}
      vim.notify = function(msg, level) table.insert(_G.notes, { msg, level }) end
    ]])
  end)

  after_each(function() vim.fn.delete(tmp, 'rf') end)

  -- The formatters chosen for a buffer named rel as filetype ft (default typescript), added without loading it (so
  -- no filetype, no LSP). Split into names and options: a mixed list/dict table can't cross RPC.
  local function formatters(rel, ft)
    return child.lua(
      [[
      local file, ft = ...
      local f = require('plugins.formatting').formatters_for(vim.fn.bufadd(file), ft)
      return { names = { unpack(f) }, lsp_format = f.lsp_format, quiet = f.quiet }
    ]],
      { path(rel), ft or 'typescript' }
    )
  end

  local notes = function() return child.lua_get('_G.notes') end

  local oxfmt = { names = { 'oxfmt' }, lsp_format = 'never' }
  local prettier = { names = { 'prettier' }, lsp_format = 'never' }
  local skipped = { names = {}, lsp_format = 'never', quiet = true }

  it('formats with oxfmt by default', function()
    tree({ ['app/package.json'] = '{}' })
    expect.equality(formatters('app/src/a.ts'), oxfmt)
    expect.equality(formatters('nothing/a.ts'), oxfmt)
  end)

  it("uses the project's Prettier when it has a Prettier config", function()
    tree({ ['app/.prettierrc'] = '{}' })
    install_prettier('app')
    expect.equality(formatters('app/src/a.ts'), prettier)
  end)

  it('counts a "prettier" key in package.json as a Prettier config', function()
    tree({ ['app/package.json'] = vim.json.encode({ prettier = { semi = false } }) })
    install_prettier('app')
    expect.equality(formatters('app/a.ts'), prettier)
  end)

  it('finds Prettier installed above the config, as in a monorepo', function()
    tree({ ['repo/packages/web/prettier.config.mjs'] = 'export default {}' })
    install_prettier('repo')
    expect.equality(formatters('repo/packages/web/a.tsx', 'typescriptreact'), prettier)
  end)

  it('prefers oxfmt when the project has an oxfmt config too', function()
    for _, config in ipairs({ '.oxfmtrc.json', '.oxfmtrc.jsonc', 'oxfmt.config.ts', 'oxfmt.config.mts' }) do
      local dir = 'app_' .. vim.uv.hrtime()
      tree({ [dir .. '/.prettierrc'] = '{}', [dir .. '/' .. config] = '{}' })
      install_prettier(dir)
      expect.equality({ config, formatters(dir .. '/a.ts') }, { config, oxfmt })
    end
  end)

  it('lets the nearer config win in a monorepo', function()
    tree({ ['repo/.oxfmtrc.json'] = '{}', ['repo/packages/web/.prettierrc'] = '{}' })
    install_prettier('repo')
    expect.equality(formatters('repo/packages/web/a.ts'), prettier)
    expect.equality(formatters('repo/packages/api/a.ts'), oxfmt)
    tree({ ['mono/.prettierrc'] = '{}', ['mono/packages/web/.oxfmtrc.json'] = '{}' })
    install_prettier('mono')
    expect.equality(formatters('mono/packages/web/a.ts'), oxfmt)
    expect.equality(formatters('mono/packages/api/a.ts'), prettier)
  end)

  it('never chooses Prettier for a filetype Prettier cannot format', function()
    tree({ ['app/.prettierrc'] = '{}', ['other/.prettierrc'] = '{}' })
    install_prettier('app')
    expect.equality(formatters('app/a.toml', 'toml'), oxfmt)
    expect.equality(formatters('other/a.toml', 'toml'), oxfmt)
    expect.equality(notes(), {})
  end)

  it('skips formatting with a warning when the configured Prettier is not installed', function()
    tree({ ['app/.prettierrc'] = '{}' })
    expect.equality(formatters('app/a.ts'), skipped)
    local got = notes()
    expect.equality(#got, 1)
    expect.equality(got[1][2], vim.log.levels.WARN)
    expect.equality(got[1][1]:find(path('app'), 1, true) ~= nil, true)
  end)

  it('warns once per project', function()
    tree({ ['app/.prettierrc'] = '{}', ['other/.prettierrc'] = '{}' })
    formatters('app/a.ts')
    formatters('app/sub/b.ts')
    expect.equality(#notes(), 1)
    formatters('other/c.ts')
    expect.equality(#notes(), 2)
  end)
end)
