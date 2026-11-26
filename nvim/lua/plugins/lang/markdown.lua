-- Markdown and MDX. markdown-oxide for links, references and backlinks (dynamicRegistration on: it needs it to
-- index new files and create unresolved ones; Neovim turns it on by default on macOS but not on Linux;
-- lspconfig's :LspToday/:LspTomorrow/:LspYesterday stay), treesitter, and render-markdown.nvim (<leader>um toggles
-- it). Formatting is conform's (the oxfmt rule).
--
-- MDX is its own filetype (0.12 doesn't detect it), not markdown.mdx, which would pull in markdown-oxide and
-- markdown's <!-- --> comments. It borrows the markdown parser (JSX/ESM isn't highlighted) and has no language
-- server: mdx_analyzer needs TypeScript's JS API, which TS 7 doesn't ship.

---@type config.Feature
return {
  name = 'Markdown',
  tools = { { 'markdown-oxide', brew = 'markdown-oxide', version = true, lsp = { 'markdown_oxide' } } },
  servers = {
    markdown_oxide = { capabilities = { workspace = { didChangeWatchedFiles = { dynamicRegistration = true } } } },
  },
  formatters = { markdown = 'oxfmt_rule', mdx = 'oxfmt_rule' },
  parsers = { 'markdown', 'markdown_inline' },
  setup = function()
    vim.filetype.add({ extension = { mdx = 'mdx' } })
    vim.treesitter.language.register('markdown', 'mdx')

    vim.api.nvim_create_autocmd('FileType', {
      group = vim.api.nvim_create_augroup('config_mdx', { clear = true }),
      pattern = 'mdx',
      desc = 'MDX comments are JSX comments',
      callback = function(ev) vim.bo[ev.buf].commentstring = '{/* %s */}' end,
    })

    -- LazyVim's look: no sign-column marks, no heading icons, code blocks only as wide as their code.
    local render_markdown = require('render-markdown')
    render_markdown.setup({
      file_types = { 'markdown', 'mdx' },
      code = { sign = false, width = 'block', right_pad = 1 },
      heading = { sign = false, icons = {} },
      checkbox = { enabled = false },
    })

    require('snacks.toggle')({
      name = 'Render Markdown',
      get = render_markdown.get,
      set = render_markdown.set,
    }):map('<leader>um')
  end,
}
