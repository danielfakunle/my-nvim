-- Treesitter: parsers from nvim-treesitter (main), highlight/folds/indent turned on per filetype.
-- Needs the tree-sitter CLI and a C compiler to build parsers (its tools below).
local M = {
  name = 'Treesitter',
  tools = {
    { 'tree-sitter', brew = 'tree-sitter-cli', version = true, note = 'builds parsers' },
    { 'cc', version = true, note = 'C compiler for parsers (Xcode Command Line Tools)' },
  },
}

-- Parsers bundled with Neovim (lua, markdown, markdown_inline, query, vim, vimdoc) are listed too, so they match the
-- plugin's queries. No jsonc (json covers it), less or tailwind (LSP-only) parser exists. Language features declare
-- their own parsers; the rest are listed by the Language feature that will declare them. config/features.lua
-- installs every Feature's parsers, these included.
M.parsers = {
  -- stylua: ignore start
  'diff', 'git_config', 'git_rebase', 'gitcommit', 'gitignore', 'printf', 'query', 'regex', 'vim', 'vimdoc',

  'bash', 'fish', -- Shell
  'toml',
  'lua', 'luadoc', 'luap',
  -- stylua: ignore end
}

-- Whether lang has the query: false, not an error, when the query doesn't parse (a parser and its queries out of
-- step after a partial :TSUpdate).
---@param lang string
---@param name string
function M.has_query(lang, name)
  local ok, query = pcall(vim.treesitter.query.get, lang, name)
  return ok and query ~= nil
end

---@param win integer
local function set_folds(win)
  vim.wo[win][0].foldmethod = 'expr'
  vim.wo[win][0].foldexpr = 'v:lua.vim.treesitter.foldexpr()'
end

function M.setup()
  local group = vim.api.nvim_create_augroup('config_treesitter', { clear = true })

  vim.api.nvim_create_autocmd('FileType', {
    group = group,
    callback = function(ev)
      local lang = vim.treesitter.language.get_lang(ev.match) or ev.match
      if not vim.treesitter.language.add(lang) then return end

      if M.has_query(lang, 'highlights') then pcall(vim.treesitter.start, ev.buf, lang) end
      vim.b[ev.buf].config_ts_folds = M.has_query(lang, 'folds') or nil
      if vim.b[ev.buf].config_ts_folds then
        for _, win in ipairs(vim.fn.win_findbuf(ev.buf)) do
          set_folds(win)
        end
      end
      if M.has_query(lang, 'indents') then vim.bo[ev.buf].indentexpr = "v:lua.require'nvim-treesitter'.indentexpr()" end
    end,
  })

  -- A buffer whose filetype was set while it was hidden (loaded by an LSP rename, say) gets its folds when shown.
  vim.api.nvim_create_autocmd('BufWinEnter', {
    group = group,
    callback = function(ev)
      if vim.b[ev.buf].config_ts_folds then set_folds(vim.api.nvim_get_current_win()) end
    end,
  })
end

-- A Feature that also exports has_query (plugins/textobjects.lua uses it).
return M
