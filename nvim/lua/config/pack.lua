-- Plugins, installed and pinned by vim.pack (lockfile: nvim/nvim-pack-lock.json).

-- Build steps keyed by plugin name, run on PackChanged. On 'install' the plugin isn't loaded yet,
-- so a hook that needs the plugin's code must `packadd` it first.
---@type table<string, fun(ev: { data: { kind: 'install'|'update'|'delete', spec: vim.pack.Spec, path: string, active: boolean } })>
local hooks = {}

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
}, { confirm = false })
