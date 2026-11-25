local M = {}

function M.new_clean_neovim()
  ---@class MiniTest.child
  ---@field setup fun()
  local child = MiniTest.new_child_neovim()

  child.setup = function()
    child.restart({ '--clean', '-u', 'scripts/minimal_init.lua' })
    child.bo.readonly = false
  end

  return child
end

-- A child that has sourced the real config, with plugins from deps/xdg (see `make install_pack`).
function M.new_config_neovim()
  local child = M.new_clean_neovim()
  local clean_setup = child.setup

  child.setup = function()
    clean_setup()
    child.cmd('luafile nvim/init.lua')
  end

  -- Exiting would write the cwd session (plugins/sessions.lua) into deps/xdg; restart() stops through this too.
  local stop = child.stop
  child.stop = function()
    if child.is_running() then pcall(child.lua, 'vim.g.minisessions_disable = true') end
    stop()
  end

  return child
end

return M
