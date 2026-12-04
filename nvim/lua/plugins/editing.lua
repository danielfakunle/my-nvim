-- Editing: mini.surround, mini.bracketed, mini.files and mini.pairs (all from mini.nvim). See "Keymap port from
-- LazyVim" and "Treesitter extras and remaining LazyVim core".

local function setup()
  local map = vim.keymap.set

  -- Auto pairs on defaults, in the command line too.
  require('mini.pairs').setup({ modes = { insert = true, command = true } })

  -- Surround on `gs*`, as in LazyVim. Sets its own maps with these descriptions.
  local surround = require('mini.surround')
  surround.setup({
    mappings = {
      add = 'gsa',
      delete = 'gsd',
      find = 'gsf',
      find_left = 'gsF',
      highlight = 'gsh',
      replace = 'gsr',
    },
  })
  -- mini.surround no longer maps this itself.
  map('n', 'gsn', surround.update_n_lines, { desc = 'Update Surround n_lines' })

  -- [ and ] motions. The comment target is off so [c/]c are free for the treesitter class moves (diff hunks in a
  -- diff), and the file target so [f/]f are the treesitter function moves (plugins/textobjects.lua). The diagnostic
  -- moves show the float already (vim.diagnostic.config().float).
  local bracketed = require('mini.bracketed')
  bracketed.setup({
    comment = { suffix = '' },
    file = { suffix = '' },
  })

  for lhs, direction in pairs({ [']e'] = 'forward', ['[e'] = 'backward' }) do
    map(
      'n',
      lhs,
      function() bracketed.diagnostic(direction, { severity = vim.diagnostic.severity.ERROR }) end,
      { desc = (direction == 'forward' and 'Next' or 'Prev') .. ' Error' }
    )
  end

  -- File explorer. Hidden files show until g. hides them, in every explorer opened after that too.
  local show_hidden = true
  local function filter(entry) return show_hidden or not vim.startswith(entry.name, '.') end

  local files = require('mini.files')
  files.setup({
    content = { filter = filter },
    windows = { preview = true, width_focus = 30, width_preview = 30 },
    mappings = {
      go_in = '<Right>',
      go_in_plus = '<CR>',
      go_out = '<Left>',
      go_out_plus = '<BS>',
      reset = '_',
    },
  })

  -- The current buffer's file, or the cwd when the buffer isn't a file on disk.
  local function current_file()
    local name = vim.api.nvim_buf_get_name(0)
    return vim.uv.fs_stat(name) and name or nil
  end

  map('n', '<leader>ee', function() files.open(current_file()) end, { desc = 'Explorer (Directory of Current File)' })
  map('n', '<leader>eE', function() files.open(vim.uv.cwd()) end, { desc = 'Explorer (cwd)' })

  local function toggle_hidden()
    show_hidden = not show_hidden
    files.refresh({ content = { filter = filter } })
  end

  local function set_cwd()
    local entry = files.get_fs_entry()
    if entry then vim.fn.chdir(vim.fs.dirname(entry.path)) end
  end

  -- Open the entry under the cursor in a new split of the target window, optionally closing the explorer.
  local function map_split(buf, lhs, direction, close_on_file)
    local function rhs()
      local target = files.get_explorer_state().target_window
      if not target then return end
      local new_target
      vim.api.nvim_win_call(target, function()
        vim.cmd('belowright ' .. direction .. ' split')
        new_target = vim.api.nvim_get_current_win()
      end)
      files.set_target_window(new_target)
      files.go_in({ close_on_file = close_on_file })
    end
    local desc = 'Open in ' .. direction .. ' split' .. (close_on_file and ' and close' or '')
    map('n', lhs, rhs, { buffer = buf, desc = desc })
  end

  local group = vim.api.nvim_create_augroup('config_editing', { clear = true })

  vim.api.nvim_create_autocmd('User', {
    group = group,
    pattern = 'MiniFilesBufferCreate',
    callback = function(ev)
      local buf = ev.data.buf_id
      map('n', 'g.', toggle_hidden, { buffer = buf, desc = 'Toggle hidden files' })
      map('n', 'gc', set_cwd, { buffer = buf, desc = 'Set cwd' })
      map_split(buf, '<C-w>s', 'horizontal', false)
      map_split(buf, '<C-w>v', 'vertical', false)
      map_split(buf, '<C-w>S', 'horizontal', true)
      map_split(buf, '<C-w>V', 'vertical', true)
    end,
  })
end

---@type config.Feature
return { clues = { ['<Leader>e'] = 'explorer', gs = 'surround' }, setup = setup }
