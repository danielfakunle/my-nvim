-- Completion: blink.cmp (v1, prebuilt fuzzy binary) with the lsp, path, snippets and buffer sources. Snippets
-- expand through vim.snippet, with friendly-snippets as the snippet library. No AI sources, and no ghost text in
-- insert mode (blink's default).

vim.pack.add({
  'https://github.com/rafamadriz/friendly-snippets',
  -- main is V2 (needs a Rust build); v1 downloads its fuzzy binary on setup().
  { src = 'https://github.com/saghen/blink.cmp', version = vim.version.range('1') },
}, { confirm = false })

require('blink.cmp').setup({
  -- <CR> accepts, <C-y> selects and accepts. See "Keymap port from LazyVim".
  keymap = {
    preset = 'enter',
    ['<C-y>'] = { 'select_and_accept' },
  },
  appearance = { nerd_font_variant = 'mono' },
  completion = {
    accept = { auto_brackets = { enabled = true } },
    menu = { draw = { treesitter = { 'lsp' } } },
    documentation = { auto_show = true, auto_show_delay_ms = 200 },
  },
  snippets = { preset = 'default' },
  sources = { default = { 'lsp', 'path', 'snippets', 'buffer' } },
  cmdline = {
    keymap = { preset = 'cmdline', ['<Right>'] = false, ['<Left>'] = false },
    completion = {
      list = { selection = { preselect = false } },
      menu = { auto_show = function() return vim.fn.getcmdtype() == ':' end },
      ghost_text = { enabled = true },
    },
  },
})
