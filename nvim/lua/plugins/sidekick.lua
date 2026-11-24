-- AI: sidekick.nvim for the CLI terminal only (Claude Code, opencode). No NES and no Copilot: no subscription,
-- so copilot-language-server is never enabled. Native terminal backend (cli.mux off by default).
-- See "sidekick.nvim CLI-only setup"; keymaps from "Keymap port from LazyVim". 'autoread' (a Neovim default)
-- lets cli.watch reload files the CLI edits. :checkhealth sidekick always reports one harmless Copilot error.

vim.pack.add({ 'https://github.com/folke/sidekick.nvim' }, { confirm = false })

-- nes.enabled must be the literal false: setup() enables NES on anything else.
require('sidekick').setup({
  nes = { enabled = false },
  copilot = { status = { enabled = false } },
})

local map = vim.keymap.set

-- A sidekick.cli function, looked up at keypress time.
local function cli(fn, opts)
  return function() require('sidekick.cli')[fn](opts) end
end

map({ 'n', 't', 'i', 'x' }, '<c-.>', cli('focus'), { desc = 'Sidekick Focus' })
map('n', '<leader>aa', cli('toggle'), { desc = 'Sidekick Toggle CLI' })
-- Only installed tools: sidekick's other default tools (aider, codex, gemini, ...) can't be removed from its config.
map('n', '<leader>as', cli('select', { filter = { installed = true } }), { desc = 'Select CLI' })
map('n', '<leader>ad', cli('close'), { desc = 'Detach a CLI Session' })
map({ 'n', 'x' }, '<leader>at', cli('send', { msg = '{this}' }), { desc = 'Send This' })
map('n', '<leader>af', cli('send', { msg = '{file}' }), { desc = 'Send File' })
map('x', '<leader>av', cli('send', { msg = '{selection}' }), { desc = 'Send Visual Selection' })
map({ 'n', 'x' }, '<leader>ap', cli('prompt'), { desc = 'Sidekick Select Prompt' })
-- Not in LazyVim: open a given tool directly.
map('n', '<leader>ac', cli('toggle', { name = 'claude', focus = true }), { desc = 'Sidekick Claude' })
map('n', '<leader>ao', cli('toggle', { name = 'opencode', focus = true }), { desc = 'Sidekick opencode' })
