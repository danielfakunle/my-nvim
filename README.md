# my-nvim

A personal Neovim 0.12+ config, inspired by [LazyVim](https://github.com/LazyVim/LazyVim) but leaning on Neovim's
builtins: plugins come from the built-in `vim.pack` (pinned in `nvim/nvim-pack-lock.json`), language servers are
enabled with `vim.lsp.enable()`, and every feature is always on (no extras, no toggle system).

External tools (language servers, formatters, lazygit, ...) are not installed by the config: there is no mason. They
come from system packages, and the config only expects them on `PATH`. A missing tool fails quietly (no server
attaches, no formatter runs); `:checkhealth config` lists what's missing.

## Install

You need Neovim 0.12+, [Homebrew](https://brew.sh), a C compiler (`xcode-select --install`) to build treesitter
parsers, and a [Nerd Font](https://www.nerdfonts.com) in your terminal.

```sh
git clone git@github.com:danielfakunle/my-nvim.git
ln -s "$PWD/my-nvim/nvim" ~/.config/nvim
```

The external tools:

```sh
brew install fd fish gh lazygit lua-language-server markdown-oxide oxfmt oxlint ripgrep ruff shfmt stylua tailwindcss-language-server tombi tree-sitter-cli ty typescript vscode-langservers-extracted vtsls yaml-language-server
```

Optional, for the AI CLI terminal (sidekick.nvim offers whichever is installed):

```sh
brew install opencode
brew install --cask claude-code
```

Prettier and ESLint are **project tools**: they're used only when a project installs them in its own
`node_modules`, never from the system.

The first start installs the plugins and treesitter parsers. Then run `:checkhealth config`: one section per
feature, a warning for each missing tool, an error for one that's installed but doesn't run. Several servers
(vtsls, oxfmt, the vscode, YAML and Tailwind servers) are Node scripts on Homebrew's `node`, so a broken Node shows
up as an error on each of them.

`:checkhealth sidekick` always reports one error, "No Copilot LSP server is enabled". It's harmless: Copilot is off
on purpose (sidekick is used for the CLI terminal only).

## Development

`~/.config/nvim` points at `nvim/`, so every edit on `main` is live in the editor. Work on a branch in its own
worktree.

- `make install`: clone mini.nvim (the test runner) into `deps/` at its locked revision and build `deps/xdg/`, the
  tests' isolated plugin tree (plugins, parsers, blink's binary), from the lockfile. Needs the network.
- `make check`: format (stylua), lint (luacheck), typecheck (lua-language-server), then the tests. Offline: the
  tests refuse to start when anything in `deps/` is missing, and never reach the network.
- `make test_file FILE=tests/test_foo.lua`: one test file.
- `make format_fix`: apply stylua.

The checks need `brew install stylua luacheck lua-language-server`.
