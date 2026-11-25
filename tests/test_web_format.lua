local expect = MiniTest.expect
local child = require('tests.helpers').new_config_neovim()

-- Projects in a fresh temp dir, built per test from { [relative path] = lines }.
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
  local bin = path(dir .. '/node_modules/.bin/prettier')
  tree({ [dir .. '/node_modules/.bin/prettier'] = { '#!/bin/sh', 'cat' } })
  vim.uv.fs_chmod(bin, tonumber('755', 8))
end

before_each(function()
  child.setup()
  tmp = vim.uv.fs_realpath(vim.fs.dirname(vim.fn.tempname())) .. '/web_format_' .. vim.uv.hrtime()
  vim.fn.mkdir(tmp, 'p')
  child.lua([[
    _G.notes = {}
    vim.notify = function(msg, level) table.insert(_G.notes, { msg, level }) end
  ]])
end)

after_each(function() vim.fn.delete(tmp, 'rf') end)

teardown(function() child.stop() end)

-- The formatters chosen for a buffer named rel, added without loading it (so no filetype, no LSP). Split into
-- names and options: a mixed list/dict table can't cross RPC.
local function formatters(rel)
  return child.lua(
    [[
    local f = require('util.web_format').formatters(vim.fn.bufadd(...))
    return { names = { unpack(f) }, lsp_format = f.lsp_format, quiet = f.quiet }
  ]],
    { path(rel) }
  )
end

local notes = function() return child.lua_get('_G.notes') end

local oxfmt = { names = { 'oxfmt' }, lsp_format = 'never' }
local prettier = { names = { 'prettier' }, lsp_format = 'never' }
local skipped = { names = {}, lsp_format = 'never', quiet = true }

describe('web_format.formatters()', function()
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
    expect.equality(formatters('repo/packages/web/a.tsx'), prettier)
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

describe('web_format.register()', function()
  it("makes the rule conform's formatter for each filetype", function()
    child.lua('require("util.web_format").register({ "web_format_a", "web_format_b" })')
    expect.equality(
      child.lua_get('require("conform").formatters_by_ft.web_format_a == require("util.web_format").formatters'),
      true
    )
    expect.equality(
      child.lua_get('require("conform").formatters_by_ft.web_format_b == require("util.web_format").formatters'),
      true
    )
  end)
end)
