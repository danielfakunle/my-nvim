-- Comments: ts-comments.nvim and TODO keywords highlighted by mini.hipatterns, searchable with Snacks grep.
-- See "Treesitter extras and remaining LazyVim core".
-- JSX commentstrings already come from nvim-treesitter's queries (0.12's `gc` reads their metadata); ts-comments
-- adds more than one comment style per language, so `gcc` also uncomments e.g. a `/* */` line in TS/JS.

local M = {}

-- A keyword counts only as a whole word followed by a colon (`TODO:`), in the highlight and the grep alike.
-- Highlight group for each keyword, from mini.hipatterns' four.
M.keywords = {
  FIX = 'MiniHipatternsFixme',
  FIXME = 'MiniHipatternsFixme',
  HACK = 'MiniHipatternsHack',
  WARN = 'MiniHipatternsHack',
  TODO = 'MiniHipatternsTodo',
  NOTE = 'MiniHipatternsNote',
  PERF = 'MiniHipatternsNote',
  TEST = 'MiniHipatternsNote',
}

-- A ripgrep regex for the keywords, e.g. `\b(FIX|TODO):`.
---@param words string[]
function M.pattern(words)
  words = vim.deepcopy(words)
  table.sort(words)
  return '\\b(' .. table.concat(words, '|') .. '):'
end

function M.setup()
  require('ts-comments').setup()

  local highlighters = {}
  for word, group in pairs(M.keywords) do
    -- %f[%w_] matches ripgrep's \b for ASCII: no word character (letters, digits, _) right before the keyword.
    highlighters[word:lower()] = { pattern = '%f[%w_]()' .. word .. '():', group = group }
  end

  require('mini.hipatterns').setup({ highlighters = highlighters })

  local root = require('util.root')

  local function grep(words, title)
    return function()
      require('snacks').picker.grep({
        cwd = root(),
        search = M.pattern(words),
        regex = true,
        live = false,
        title = title,
      })
    end
  end

  local map = vim.keymap.set
  map('n', '<leader>st', grep(vim.tbl_keys(M.keywords), 'Todo'), { desc = 'Todo' })
  map('n', '<leader>sT', grep({ 'TODO', 'FIX', 'FIXME' }, 'Todo/Fix/Fixme'), { desc = 'Todo/Fix/Fixme' })
end

-- A Feature (setup) that also exports its keywords and their pattern, readable without setup.
return M
