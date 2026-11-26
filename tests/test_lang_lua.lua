local expect = MiniTest.expect
local helpers = require('tests.helpers')
local child = helpers.new_config_neovim()
local clean = helpers.new_clean_neovim()

before_each(function() child.setup() end)

teardown(function()
  child.stop()
  clean.stop()
end)

-- The blink sources a buffer of filetype ft completes from, sorted (blink's order isn't meaningful: ranking comes
-- from score_offset). FileType is ignored, so no server starts.
local function enabled_sources(ft)
  return child.lua(
    [[
    vim.cmd.enew()
    vim.o.eventignore = 'FileType'
    vim.bo.filetype = ...
    vim.o.eventignore = ''
    local ids = require('blink.cmp.sources.lib').get_enabled_provider_ids('default')
    table.sort(ids)
    return ids
  ]],
    { ft }
  )
end

describe('lua', function()
  it('declares its server, formatter, parsers and tools, and does nothing when required', function()
    clean.setup()
    local declared = clean.lua([[
      local lua = require('plugins.lang.lua')
      return {
        servers = vim.tbl_keys(lua.servers),
        formatters = lua.formatters,
        parsers = lua.parsers,
        tools = vim.tbl_map(function(tool) return tool[1] end, lua.tools),
        setup = type(lua.setup),
        enabled = vim.lsp.is_enabled('lua_ls'),
        loaded = vim.tbl_filter(
          function(name) return package.loaded[name] ~= nil end,
          { 'lazydev', 'blink.cmp', 'plugins.formatting' }
        ),
      }
    ]])
    expect.equality(declared, {
      servers = { 'lua_ls' },
      formatters = { lua = { 'stylua' } },
      parsers = { 'lua', 'luadoc', 'luap' },
      tools = { 'lua-language-server', 'stylua' },
      setup = 'function',
      enabled = false,
      loaded = {},
    })
  end)

  it('enables lua_ls', function() expect.equality(child.lua_get('vim.lsp.is_enabled("lua_ls")'), true) end)

  it("keeps lspconfig's definition", function()
    expect.equality(child.lua_get('vim.lsp.config.lua_ls.cmd'), { 'lua-language-server' })
    expect.equality(child.lua_get('vim.lsp.config.lua_ls.filetypes'), { 'lua' })
  end)

  it(
    "adds LazyVim's settings on top of lspconfig's",
    function()
      expect.equality(child.lua_get('vim.lsp.config.lua_ls.settings.Lua'), {
        workspace = { checkThirdParty = false },
        codeLens = { enable = true },
        completion = { callSnippet = 'Replace' },
        doc = { privateName = { '^_' } },
        hint = {
          enable = true,
          setType = false,
          paramType = true,
          paramName = 'Disable',
          semicolon = 'Disable',
          arrayIndex = 'Disable',
        },
      })
    end
  )

  it('sets up lazydev on its defaults', function()
    -- Only setup() creates the command (lazydev.config would run setup() on first access).
    expect.equality(child.fn.exists(':LazyDev'), 2)
    -- No library entries: the runtime is its only library.
    expect.equality(
      child.lua_get('vim.tbl_map(function(lib) return lib.path end, require("lazydev.config").libs)'),
      { child.env.VIMRUNTIME }
    )
    expect.equality(child.lua_get('require("lazydev.config").is_enabled(vim.fn.getcwd())'), true)
  end)

  it('adds the lazydev completion source for lua only, on top of the defaults', function()
    expect.equality(enabled_sources('lua'), { 'buffer', 'lazydev', 'lsp', 'path', 'snippets' })
    expect.equality(enabled_sources('python'), { 'buffer', 'lsp', 'path', 'snippets' })
    expect.equality(child.lua_get('require("blink.cmp.config").sources.providers.lazydev'), {
      name = 'LazyDev',
      module = 'lazydev.integrations.blink',
      score_offset = 100,
    })
  end)

  it(
    'formats with stylua only',
    function() expect.equality(child.lua_get('require("plugins.formatting").registered().lua'), { 'stylua' }) end
  )

  it('has the lua, luadoc and luap parsers', function()
    for _, lang in ipairs({ 'lua', 'luadoc', 'luap' }) do
      expect.equality({ lang, child.lua_get('pcall(vim.treesitter.language.add, ...)', { lang }) }, { lang, true })
    end
  end)
end)
