-- Treesitter: parsers from nvim-treesitter (main), highlight/folds/indent turned on per filetype.
-- Needs the tree-sitter CLI and a C compiler to build parsers (`brew install tree-sitter-cli`).
local M = {}

-- Parsers bundled with Neovim (lua, markdown, markdown_inline, query, vim, vimdoc) are listed too, so they match the
-- plugin's queries. No jsonc (json covers it), less or tailwind (LSP-only) parser exists.
M.parsers = {
  -- stylua: ignore start
  'bash', 'css', 'diff', 'fish', 'git_config', 'git_rebase', 'gitcommit', 'gitignore', 'html', 'javascript', 'jsdoc',
  'json', 'json5', 'lua', 'luadoc', 'luap', 'markdown', 'markdown_inline', 'printf', 'python', 'query', 'regex',
  'scss', 'toml', 'tsx', 'typescript', 'vim', 'vimdoc', 'yaml',
  -- stylua: ignore end
}

-- Async, and a no-op for parsers already installed, so it's safe on every startup.
require('nvim-treesitter').install(M.parsers)

vim.api.nvim_create_autocmd('FileType', {
  group = vim.api.nvim_create_augroup('config_treesitter', { clear = true }),
  callback = function(ev)
    local lang = vim.treesitter.language.get_lang(ev.match) or ev.match
    if not vim.treesitter.language.add(lang) then return end

    if vim.treesitter.query.get(lang, 'highlights') then pcall(vim.treesitter.start, ev.buf, lang) end
    if vim.treesitter.query.get(lang, 'folds') then
      for _, win in ipairs(vim.fn.win_findbuf(ev.buf)) do
        vim.wo[win][0].foldmethod = 'expr'
        vim.wo[win][0].foldexpr = 'v:lua.vim.treesitter.foldexpr()'
      end
    end
    if vim.treesitter.query.get(lang, 'indents') then
      vim.bo[ev.buf].indentexpr = "v:lua.require'nvim-treesitter'.indentexpr()"
    end
  end,
})

return M
