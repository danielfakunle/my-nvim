-- See "Options and autocmds port from LazyVim".

local function augroup(name) return vim.api.nvim_create_augroup('config_' .. name, { clear = true }) end
local autocmd = vim.api.nvim_create_autocmd

-- Neovim already checks when the terminal regains focus (vim_diff.txt, 'autoread'); this covers leaving a terminal.
autocmd({ 'TermClose', 'TermLeave' }, {
  group = augroup('checktime'),
  desc = 'Reload files changed outside Neovim',
  callback = function()
    if vim.o.buftype ~= 'nofile' then vim.cmd('checktime') end
  end,
})

autocmd('TextYankPost', {
  group = augroup('highlight_yank'),
  desc = 'Highlight yanked text',
  callback = function() vim.hl.on_yank() end,
})

autocmd('VimResized', {
  group = augroup('resize_splits'),
  desc = 'Equalize splits in every tab',
  -- Not tabdo: that would move the previous tab (g<Tab>) and fire Enter events in every tab.
  callback = function()
    for _, tab in ipairs(vim.api.nvim_list_tabpages()) do
      vim.api.nvim_win_call(vim.api.nvim_tabpage_get_win(tab), function() vim.cmd('wincmd =') end)
    end
  end,
})

autocmd('BufReadPost', {
  group = augroup('last_loc'),
  desc = 'Restore the last cursor position',
  callback = function(ev)
    local buf = ev.buf
    -- At startup, filetype detection is turned on after init.lua, so its BufReadPost autocmd runs after this one.
    local ft = vim.bo[buf].filetype
    if ft == '' then ft = vim.filetype.match({ buf = buf }) or '' end
    if ft == 'gitcommit' or vim.b[buf].config_last_loc then return end
    vim.b[buf].config_last_loc = true
    local mark = vim.api.nvim_buf_get_mark(buf, '"')
    if mark[1] > 0 and mark[1] <= vim.api.nvim_buf_line_count(buf) then pcall(vim.api.nvim_win_set_cursor, 0, mark) end
  end,
})

autocmd('FileType', {
  group = augroup('close_with_q'),
  pattern = { 'help', 'qf', 'checkhealth', 'gitsigns-blame' },
  desc = 'Close helper windows with q',
  callback = function(ev)
    vim.bo[ev.buf].buflisted = false
    vim.schedule(function()
      if not vim.api.nvim_buf_is_valid(ev.buf) then return end
      vim.keymap.set('n', 'q', function()
        pcall(vim.cmd.close) -- E444 in the last window: deleting the buffer is enough there
        pcall(vim.api.nvim_buf_delete, ev.buf, { force = true })
      end, { buffer = ev.buf, silent = true, desc = 'Quit buffer' })
    end)
  end,
})

autocmd('FileType', {
  group = augroup('man_unlisted'),
  pattern = 'man',
  desc = 'Unlist man pages',
  callback = function(ev) vim.bo[ev.buf].buflisted = false end,
})

autocmd('FileType', {
  group = augroup('wrap_spell'),
  pattern = { 'text', 'plaintex', 'typst', 'gitcommit', 'markdown', 'mdx' },
  desc = 'Wrap and spell-check prose',
  callback = function()
    vim.opt_local.wrap = true
    vim.opt_local.spell = true
  end,
})

autocmd('BufWritePre', {
  group = augroup('auto_create_dir'),
  desc = 'Create missing parent directories on write',
  callback = function(ev)
    if ev.match:match('^%w%w+:[\\/][\\/]') then return end
    local file = vim.uv.fs_realpath(ev.match) or ev.match
    vim.fn.mkdir(vim.fn.fnamemodify(file, ':p:h'), 'p')
  end,
})
