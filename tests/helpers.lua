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

return M
