# sidekick.nvim: CLI-only setup (Claude Code + opencode, no Copilot)

Research for issue #6. Checked 2026-11-22 against `folke/sidekick.nvim` `main` at
`3d80a47` (2026-09-08; latest tag `v2.3.0`, 2026-03-20) and the local LazyVim extra
`docs/reference/lazyvim/lua/lazyvim/plugins/extras/ai/sidekick.lua`.

Sources: README ([R]), `lua/sidekick/config.lua` ([C]), `lua/sidekick/nes/init.lua` ([N]),
`lua/sidekick/status.lua` ([S]), `lua/sidekick/health.lua` ([H]), `lua/sidekick/cli/tool.lua` ([T]),
`lua/sidekick/cli/state.lua` ([ST]), `lua/sidekick/cli/session/*.lua` ([SE]), `lua/sidekick/cli/picker/init.lua` ([P]),
`sk/cli/{claude,opencode}.lua` ([SK]). All paths are in https://github.com/folke/sidekick.nvim/tree/main.

## Answer

### 1. Disabling NES cleanly

- Set `nes = { enabled = false }`. The README FAQ ("Can I use this without NES, just for CLI tools?")
  gives exactly this, and says Copilot is needed **only** for NES [R].
- It must be the literal `false`. `Config.setup` runs `if M.nes.enabled ~= false then require("sidekick.nes").enable() end` [C].
  The default value is a function, so anything other than `false` turns NES on.
- With `false`, `nes.enable()` never runs and `nes.setup()` never registers its autocmds (LspNotify, BufEnter `didFocus`, …) [N].
  Nothing goes looking for `copilot-language-server`. sidekick never starts an LSP on its own; NES needs the
  user to `vim.lsp.enable` a copilot config [R]. So: **don't enable `copilot` in `vim.lsp.enable`**, and don't install it.
- Also set `copilot = { status = { enabled = false } }`. `status.setup()` always runs and, when this flag is on, registers an
  `LspAttach` autocmd that only acts on clients whose name contains "copilot" [S]. Leaving it on does no harm, but turning it off is cleaner.
- **Cosmetic catch:** `:checkhealth sidekick` still reports `error("No Copilot LSP server is enabled …")`. The check runs
  unconditionally and ignores `nes.enabled` [H]. Ignore that error. Nothing in the source turns it off.
- LazyVim's extra adds `copilot` to the lspconfig servers only when `nes.enabled ~= false`, and binds `<tab>` in normal mode to
  `ai_nes`. A CLI-only setup drops both, and the `<leader>uN` NES toggle too.

### 2. Tool config for claude + opencode

- Every tool's defaults load from the runtime file `sk/cli/<name>.lua`, then get deep-merged with `opts.cli.tools[name]` [T][C].
  That means **`claude = {}` and `opencode = {}` need no config** (both are already in the default `tools` table):
  - claude: `cmd = { "claude" }`, `resume = { "--resume" }`, `continue = { "--continue" }`, plus a `format` that rewrites locations
    into Claude's `@file#L1-2` syntax [SK].
  - opencode: `cmd = { "opencode" }`, `env.OPENCODE_THEME = "system"`, `continue = { "--continue" }`, `native_scroll = true`,
    and terminal key `<a-p>` = prompt [SK]. On Unix with `lsof` present, it also registers an **external session backend**. That
    backend finds opencode processes already running and listening on TCP, then sends text to them over HTTP (`/tui/append-prompt`,
    `/tui/submit-prompt`). So sidekick can also drive an opencode you started outside Neovim, if it's in the same cwd [SK].
- **The other tools can't be removed.** The config is `tbl_deep_extend("force", defaults, opts)`, so leaving a tool out
  doesn't delete it (aider, codex, gemini, …) [C]. The selector's sort puts installed tools first [ST]. To list only what's on
  `$PATH`, use `require("sidekick.cli").select({ filter = { installed = true } })` (the README and LazyVim mention this in a comment).
  With only `claude` and `opencode` installed, that gives exactly those two.
- To open one directly: `require("sidekick.cli").toggle({ name = "claude", focus = true })` (README example `<leader>ac`) [R].
  The same works with `name = "opencode"`.
- Set `vim.o.autoread = true`. The health check warns without it, and `cli.watch` (on by default) reloads files the CLI edits [H][C].

### 3. snacks.nvim dependency

snacks is **optional** [R]. Here's what touches it:

- **Tool and prompt selection** (`cli.select()`, `cli.prompt()`) call **`vim.ui.select`** with `snacks` format hints (`cli/ui/select.lua`, `cli/ui/prompt.lua`).
  If snacks' **picker** module is enabled with `ui_select = true` (its default), you get the nicer formatting. Otherwise the plain
  `vim.ui.select` works.
- **File/buffer pickers inside the CLI terminal** (`<c-f>`, `<c-b>`) use `cli.picker = "snacks"`, which falls back to
  telescope and then fzf-lua [P]. That needs the snacks **picker** module.
- **Sending from a picker to the CLI** (optional `sidekick_send` action on `<a-a>`) needs the snacks **picker** module [R].
- `Snacks.debug` only shows up in `debug.lua`. Nothing uses `Snacks.terminal`, `input`, `win` or `notify`.

So the **picker** module is the only one sidekick uses, and it's already enabled in this config. Nothing new to add.

### 4. Terminal backend options

- **Default: native Neovim terminal.** `cli.mux.enabled = false`, and the session backend is `"terminal"`
  (`jobstart(cmd, { term = true })`) [C][SE]. Sessions end when Neovim exits. The window layout comes from `cli.win.layout`:
  `"right"` (default, 80 cols) | `"left"` | `"bottom"` | `"top"` | `"float"` (0.9×0.9) [C].
- **tmux / zellij** (`cli.mux = { enabled = true, backend = "tmux"|"zellij" }`; the default backend is zellij if `$ZELLIJ` is set,
  otherwise tmux). The CLI runs inside a multiplexer session, so it **survives Neovim restarts** and you can reattach [R][C].
  `mux.create`: `"terminal"` (show the mux session in a Neovim terminal window, default), `"window"` / `"split"` (when Neovim
  is itself running inside tmux, open a tmux window or split instead). **zellij only supports `"terminal"`** [C][SE].
- Session detection uses `ps` and `lsof` on Unix [R][H]. Both come with macOS.

### 5. LazyVim's sidekick keymaps (extra `ai/sidekick.lua`)

| Key | Mode | Action |
| --- | --- | --- |
| `<leader>a` | n, v | `+ai` group |
| `<c-.>` | n, t, i, x | `cli.focus()` |
| `<leader>aa` | n | `cli.toggle()` |
| `<leader>as` | n | `cli.select()` (comment suggests `{ filter = { installed = true } }`) |
| `<leader>ad` | n | `cli.close()` (detach session) |
| `<leader>at` | n, x | `cli.send({ msg = "{this}" })` |
| `<leader>af` | n | `cli.send({ msg = "{file}" })` |
| `<leader>av` | x | `cli.send({ msg = "{selection}" })` |
| `<leader>ap` | n, x | `cli.prompt()` |
| `<tab>` | n | NES jump/apply (**drop**) |
| `<leader>uN` | n | Snacks toggle for NES (**drop**) |
| `<a-a>` | snacks picker input | `sidekick_send` action |

These match the README's `setup_base` keys exactly, minus the README's `<leader>ac` Claude example [R]. LazyVim also adds two
lualine components: Copilot status, which you can drop, and the CLI session count from `require("sidekick.status").cli()`.

Default keys **inside** the CLI terminal window (`cli.win.keys`) [C]: `<c-b>` buffers, `<c-f>` files, `q` / `<c-q>` (n) hide,
`<c-.>` hide, `<c-z>` blur, `<c-p>` prompt (opencode overrides it to `<a-p>`), `<c-q>` (t) stopinsert, `<c-h/j/k/l>` window nav
(non-float layouts only). These overlap with any builtin `<c-h/j/k/l>` window-nav maps, but that's fine since they do the same thing.

## Proposed config (vim.pack, no lazy-loading)

The repo has no `plugin/` directory, so `setup()` **must be called** explicitly [C].

```lua
vim.pack.add({ 'https://github.com/folke/sidekick.nvim' })
vim.o.autoread = true

require('sidekick').setup({
  nes = { enabled = false },
  copilot = { status = { enabled = false } },
  cli = {
    -- mux = { enabled = true, backend = 'tmux' }, -- opt-in persistence
    tools = { claude = {}, opencode = {} }, -- defaults are fine; listed for clarity
  },
})

local cli = function(fn, opts) return function() require('sidekick.cli')[fn](opts) end end
vim.keymap.set({ 'n', 't', 'i', 'x' }, '<c-.>', cli('focus'), { desc = 'Sidekick Focus' })
vim.keymap.set('n', '<leader>aa', cli('toggle'), { desc = 'Sidekick Toggle CLI' })
vim.keymap.set('n', '<leader>as', cli('select', { filter = { installed = true } }), { desc = 'Select CLI' })
vim.keymap.set('n', '<leader>ad', cli('close'), { desc = 'Detach a CLI Session' })
vim.keymap.set({ 'n', 'x' }, '<leader>at', cli('send', { msg = '{this}' }), { desc = 'Send This' })
vim.keymap.set('n', '<leader>af', cli('send', { msg = '{file}' }), { desc = 'Send File' })
vim.keymap.set('x', '<leader>av', cli('send', { msg = '{selection}' }), { desc = 'Send Visual Selection' })
vim.keymap.set({ 'n', 'x' }, '<leader>ap', cli('prompt'), { desc = 'Sidekick Select Prompt' })
vim.keymap.set('n', '<leader>ac', cli('toggle', { name = 'claude', focus = true }), { desc = 'Sidekick Claude' })
vim.keymap.set('n', '<leader>ao', cli('toggle', { name = 'opencode', focus = true }), { desc = 'Sidekick opencode' })
```

`<leader>ac` and `<leader>ao` are additions here; LazyVim's extra doesn't have them. If you want the snacks picker integration,
add the `sidekick_send` action and the `<a-a>` key to the snacks picker opts as shown in the README.

## Things that might affect other tickets

- `:checkhealth sidekick` will always show one Copilot **error** in this setup. It's expected and harmless.
- `<c-.>` is a global terminal-mode map. Make sure the terminal/lazygit tickets don't bind it to something else.
- opencode's external-session backend looks for running opencode servers via `lsof`. This needs no setup, but it means sidekick
  can attach to an opencode you launched in another terminal.
- Neovim `>= 0.11.2` is required [R]. 0.12 is fine.
