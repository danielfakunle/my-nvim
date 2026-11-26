local M = {}

function M.new_clean_neovim()
  ---@class MiniTest.child
  ---@field setup fun()
  local child = MiniTest.new_child_neovim()

  child.setup = function()
    child.restart({ '--clean', '-u', 'scripts/minimal_init.lua' })
    child.bo.readonly = false
  end

  -- Exiting a child that sourced the config would write the cwd session (plugins/sessions.lua) into deps/xdg;
  -- restart() stops through this too.
  local stop = child.stop
  child.stop = function()
    if child.is_running() then pcall(child.lua, 'vim.g.minisessions_disable = true') end
    stop()
  end

  return child
end

-- A child that has sourced the real config, with plugins from deps/xdg (see `make install_pack`).
function M.new_config_neovim()
  local child = M.new_clean_neovim()
  local clean_setup = child.setup

  child.setup = function()
    clean_setup()
    -- Tests never start a real language server. Every server process starts in vim.lsp.rpc.start() (or connects
    -- in rpc.connect()), whether cmd is a list or one of lspconfig's cmd functions; in-process fakes never reach
    -- it. So both refuse, quietly, and the server's name goes in _G.refused_servers.
    child.lua([[
      _G.refused_servers = {}
      local rpc, start, name = require('vim.lsp.rpc'), vim.lsp.start, nil
      local function refuse()
        table.insert(_G.refused_servers, name)
        error('tests never start a real language server', 0)
      end
      rpc.start, rpc.connect = refuse, function() return refuse end
      vim.lsp.start = function(config, opts)
        name = config.name
        return start(config, vim.tbl_extend('force', opts or {}, { silent = true }))
      end
    ]])
    child.cmd('luafile nvim/init.lua')
  end

  return child
end

-- The desc of the mode map for lhs, as buffer buf (default the current one) sees it.
---@param child MiniTest.child
---@param mode string
---@param lhs string
---@param buf? integer
function M.desc(child, mode, lhs, buf)
  return child.lua(
    'local lhs, mode, buf = ...; return vim.api.nvim_buf_call(buf, function() return vim.fn.maparg(lhs, mode, false, true).desc end)',
    { lhs, mode, buf or 0 }
  )
end

-- Replace Snacks functions (by dotted path, e.g. 'picker.files') with recorders of their arguments, so keymaps open
-- nothing. M.calls() returns what they recorded.
---@param child MiniTest.child
---@param paths string[]
function M.record_snacks(child, paths)
  child.lua(
    [=[
    _G.calls = {}
    for _, path in ipairs(...) do
      local parts = vim.split(path, '.', { plain = true })
      local t = require('snacks')
      for i = 1, #parts - 1 do t = t[parts[i]] end
      t[parts[#parts]] = function(...) table.insert(_G.calls, { path, ... }) end
    end
  ]=],
    { paths }
  )
end

-- The calls a recorder put in the child's _G.calls (M.record_snacks's, or a test file's own), oldest first.
---@param child MiniTest.child
function M.calls(child) return child.lua_get('_G.calls') end

return M
