-- Plugins, installed and pinned by vim.pack (lockfile: nvim/nvim-pack-lock.json). Every plugin is added here, in
-- one call, so all of them are on the runtimepath before any Feature runs.

local M = {}

-- Each entry names the Features that use it.
---@type (string|vim.pack.Spec)[]
M.specs = {
  { src = 'https://github.com/catppuccin/nvim', name = 'catppuccin' }, -- colorscheme (init.lua)
  'https://github.com/nvim-mini/mini.nvim', -- editing, textobjects, ui, comments, sessions
  'https://github.com/nvim-treesitter/nvim-treesitter', -- treesitter
  'https://github.com/folke/snacks.nvim', -- Snacks (snacks_core), and toggles, pickers and keymaps across Features
  'https://github.com/nvim-treesitter/nvim-treesitter-textobjects', -- textobjects
  'https://github.com/lewis6991/gitsigns.nvim', -- git
  'https://github.com/folke/ts-comments.nvim', -- comments
  'https://github.com/neovim/nvim-lspconfig', -- LSP core, and every Language feature's servers
  'https://github.com/rafamadriz/friendly-snippets', -- completion
  -- completion. main is V2 (needs a Rust build); v1 downloads its fuzzy binary on setup().
  { src = 'https://github.com/saghen/blink.cmp', version = vim.version.range('1') },
  'https://github.com/stevearc/conform.nvim', -- formatting
  'https://github.com/folke/sidekick.nvim', -- AI (sidekick)
  'https://github.com/b0o/SchemaStore.nvim', -- JSON and YAML
  'https://github.com/MeanderingProgrammer/render-markdown.nvim', -- Markdown
  'https://github.com/folke/lazydev.nvim', -- Lua
}

-- Build steps keyed by plugin name, run on PackChanged. On 'install' the plugin isn't loaded yet,
-- so a hook that needs the plugin's code must `packadd` it first.
---@type table<string, fun(ev: { data: vim.event.packchanged.data })>
local hooks = {
  -- Parser revisions are pinned by the plugin, so rebuild them whenever it changes.
  ['nvim-treesitter'] = function()
    vim.cmd.packadd('nvim-treesitter')
    vim.cmd('TSUpdate')
  end,
}

-- Must exist before vim.pack.add(), or installs triggered by it are missed.
vim.api.nvim_create_autocmd('PackChanged', {
  group = vim.api.nvim_create_augroup('config_pack', { clear = true }),
  callback = function(ev)
    local hook = hooks[ev.data.spec.name]
    if hook and ev.data.kind ~= 'delete' then hook(ev) end
  end,
})

-- confirm = false: install new plugins without the confirmation prompt.
vim.pack.add(M.specs, { confirm = false })

-- Shortcuts for vim.pack's Lua API (Neovim ships no commands for it). See :h vim.pack.
local function plugin_names()
  return vim.tbl_map(function(p) return p.spec.name end, vim.pack.get(nil, { info = false }))
end
local command = vim.api.nvim_create_user_command

command('PackUpdate', function(o)
  if #o.fargs == 0 then
    vim.pack.update()
  else
    vim.pack.update(o.fargs)
  end
end, {
  nargs = '*',
  complete = function(arglead)
    return vim.tbl_filter(function(name) return vim.startswith(name, arglead) end, plugin_names())
  end,
  desc = 'Update plugins (all, or the named ones); review, then :write to apply',
})

command(
  'PackStatus',
  function() vim.pack.update(nil, { offline = true }) end,
  { desc = 'Review installed plugins without fetching' }
)

command(
  'PackSync',
  function() vim.pack.update(nil, { target = 'lockfile' }) end,
  { desc = 'Bring plugins to their lockfile revisions' }
)

command('PackClean', function()
  local unused = vim
    .iter(vim.pack.get(nil, { info = false }))
    :filter(function(p) return not p.active end)
    :map(function(p) return p.spec.name end)
    :totable()
  if #unused == 0 then return vim.notify('vim.pack: nothing to clean') end
  vim.pack.del(unused)
end, { desc = 'Delete plugins that are on disk but no longer in the config' })

return M
