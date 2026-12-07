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

    -- 0.12's gc asks every filetype of a treesitter language for its commentstring, in pairs() order, and keeps the
    -- last answer that isn't '' (a nil counts). The markdown parser's filetypes are markdown, then pandoc and mdx in
    -- either order, so a markdown buffer could get mdx's {/* */}. It didn't on text lines only because ts-comments
    -- answers nil for markdown_inline, the tree they're in, and gc then falls back to the buffer's own commentstring.
    -- A thematic break or an indented code block is only in the markdown tree. So in a buffer of one of the parser's
    -- filetypes, each of them answers with the buffer's own. Wraps ts-comments' get_option: plugins.comments sets
    -- up first.
    local get_option = vim.filetype.get_option
    ---@diagnostic disable-next-line: duplicate-set-field
    vim.filetype.get_option = function(filetype, option)
      local get_lang, buf_filetype = vim.treesitter.language.get_lang, vim.bo.filetype
      if option == 'commentstring' and get_lang(filetype) == 'markdown' and get_lang(buf_filetype) == 'markdown' then
        filetype = buf_filetype
      end
      return get_option(filetype, option)
    end

    -- LazyVim's look: no sign-column marks, no heading icons, code blocks only as wide as their code.
    local render_markdown = require('render-markdown')
    render_markdown.setup({
      file_types = { 'markdown', 'mdx' },
      code = {
        sign = false,
        width = 'block',
        right_pad = 1,
        highlight = '',
        highlight_border = '',
        highlight_inline = '',
      },
      heading = { sign = false, position = 'inline', backgrounds = {} },
      pipe_table = {
        wrap = false,
      },
    })

    require('snacks.toggle')({
      name = 'Render Markdown',
      get = render_markdown.get,
      set = render_markdown.set,
    }):map('<leader>um')
  end,
}
