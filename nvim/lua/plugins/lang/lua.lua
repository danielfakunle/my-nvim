-- Lua: lua_ls with LazyVim's settings, lazydev.nvim for Neovim-runtime and plugin awareness (with a blink source for
-- its completions), and conform's stylua for formatting (project stylua.toml, then .editorconfig, then StyLua's
-- defaults). Linting is lua_ls' diagnostics only; luacheck stays a `make lint` tool.
-- External tools: `brew install lua-language-server stylua`.

vim.pack.add({ 'https://github.com/folke/lazydev.nvim' }, { confirm = false })

-- Defaults: no extra library entries, on in every Lua workspace (a project's .luarc.json still wins in LuaLS).
require('lazydev').setup()

vim.lsp.config('lua_ls', {
  on_init = require('util.lsp').no_formatting,
  -- On top of lspconfig's codeLens and hint defaults.
  settings = {
    Lua = {
      workspace = { checkThirdParty = false },
      completion = { callSnippet = 'Replace' },
      doc = { privateName = { '^_' } },
      hint = { setType = false, paramType = true, paramName = 'Disable', arrayIndex = 'Disable' },
    },
  },
})

vim.lsp.enable('lua_ls')

-- Same as sources.per_filetype.lua = { 'lazydev', inherit_defaults = true }: lua keeps lsp/path/snippets/buffer.
local blink = require('blink.cmp')
blink.add_source_provider('lazydev', { name = 'LazyDev', module = 'lazydev.integrations.blink', score_offset = 100 })
blink.add_filetype_source('lua', 'lazydev')

require('plugins.formatting').register({ lua = { 'stylua' } })
