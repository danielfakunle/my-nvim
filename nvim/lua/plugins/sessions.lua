-- Sessions: mini.sessions (from mini.nvim), one global session per cwd, written on exit.
-- See "Treesitter extras and remaining LazyVim core".

local function setup()
  local sessions = require('mini.sessions')
  local map = vim.keymap.set
  local warn = vim.log.levels.WARN

  -- Whether this instance writes its session. <leader>qd turns it off.
  local save = true

  -- The cwd's session name: its path with `~` for home and `%` for `/`, e.g. `~%Developer%my-nvim`.
  local function cwd_session() return (vim.fn.fnamemodify(vim.fn.getcwd(), ':~'):gsub('/', '%%')) end

  -- A session is only worth writing when a listed buffer is a file on disk.
  local function has_file()
    for _, buf in ipairs(vim.api.nvim_list_bufs()) do
      local name = vim.api.nvim_buf_get_name(buf)
      if vim.bo[buf].buflisted and vim.bo[buf].buftype == '' and vim.fn.filereadable(name) == 1 then return true end
    end
    return false
  end

  local function write_cwd_session()
    if save and has_file() then sessions.write(cwd_session(), { force = true, verbose = false }) end
  end

  sessions.setup({
    autoread = false,
    -- The config_sessions autocmd writes instead: the cwd's session, not the one last read.
    autowrite = false,
    -- Global sessions only, no project-local Session.vim.
    file = '',
    hooks = {
      pre = {
        -- Switching to another session writes the one being left (what autowrite would do), by the exit rule.
        read = function(data)
          if data.name ~= cwd_session() then write_cwd_session() end
        end,
      },
    },
    verbose = { write = false },
  })

  vim.api.nvim_create_autocmd('VimLeavePre', {
    group = vim.api.nvim_create_augroup('config_sessions', { clear = true }),
    desc = 'Write the cwd session',
    callback = write_cwd_session,
  })

  -- mini.sessions raises errors (e.g. unsaved buffers block a read): show them as a notification, not a traceback.
  local function notify_errors(f)
    return function()
      local ok, err = pcall(f)
      if not ok then vim.notify(tostring(err), vim.log.levels.ERROR) end
    end
  end

  local function session_path(name) return sessions.config.directory .. '/' .. name end

  map(
    'n',
    '<leader>qs',
    notify_errors(function()
      local name = cwd_session()
      if vim.fn.filereadable(session_path(name)) == 0 then
        return vim.notify('No session for ' .. vim.fn.fnamemodify(vim.fn.getcwd(), ':~'), warn)
      end
      sessions.read(name)
    end),
    { desc = 'Restore Session' }
  )

  map('n', '<leader>qS', notify_errors(function() sessions.select() end), { desc = 'Select Session' })

  map(
    'n',
    '<leader>ql',
    notify_errors(function()
      if #vim.fn.readdir(sessions.config.directory) == 0 then return vim.notify('No sessions yet', warn) end
      -- Without a local session, read() refreshes the detected sessions and reads the latest (get_latest()).
      sessions.read()
    end),
    { desc = 'Restore Last Session' }
  )

  map('n', '<leader>qd', function() save = false end, { desc = "Don't Save Current Session" })
end

---@type config.Feature
return {
  -- Shared with core keymaps' <leader>qq.
  clues = { ['<Leader>q'] = 'quit/session' },
  setup = setup,
}
