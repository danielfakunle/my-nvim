-- Plugins, installed and pinned by vim.pack (lockfile: nvim/nvim-pack-lock.json).

-- Build steps keyed by plugin name, run on PackChanged. On 'install' the plugin isn't loaded yet,
-- so a hook that needs the plugin's code must `packadd` it first.
---@type table<string, fun(ev: { data: { kind: 'install'|'update'|'delete', spec: vim.pack.Spec, path: string, active: boolean } })>
local hooks = {
  -- Parser revisions are pinned by the plugin, so rebuild them whenever it changes.
  ['nvim-treesitter'] = function()
    vim.cmd.packadd('nvim-treesitter')
    vim.cmd('TSUpdate')
  end,
}

-- Must exist before the first vim.pack.add(), or installs triggered by it are missed.
vim.api.nvim_create_autocmd('PackChanged', {
  group = vim.api.nvim_create_augroup('config_pack', { clear = true }),
  callback = function(ev)
    local hook = hooks[ev.data.spec.name]
    if hook and ev.data.kind ~= 'delete' then hook(ev) end
  end,
})

-- confirm = false: install new plugins without the confirmation prompt.
vim.pack.add({
  'https://github.com/nvim-mini/mini.nvim',
  'https://github.com/nvim-treesitter/nvim-treesitter',
}, { confirm = false })

-- Shortcuts for vim.pack's Lua API (Neovim ships no commands for it). See :h vim.pack.
local function plugin_names()
  return vim.tbl_map(function(p) return p.spec.name end, vim.pack.get())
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
    .iter(vim.pack.get())
    :filter(function(p) return not p.active end)
    :map(function(p) return p.spec.name end)
    :totable()
  if #unused == 0 then return vim.notify('vim.pack: nothing to clean') end
  vim.pack.del(unused)
end, { desc = 'Delete plugins that are on disk but no longer in the config' })
