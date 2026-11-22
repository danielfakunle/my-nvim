# Built-in vim.pack instead of lazy.nvim

Plugins are managed by Neovim 0.12's built-in `vim.pack`, not lazy.nvim, even though the config is inspired by LazyVim, which is built on lazy.nvim. The config leans on Neovim builtins wherever one exists, and at this config's small plugin count, lazy-loading saves too little startup time to justify a plugin manager framework.

## Consequences

- No lazy-loading: every plugin loads at startup. If startup time ever becomes a problem, defer the expensive setup by hand rather than switching plugin managers.
- LazyVim's plugin specs (`opts`, `keys`, `event`, `dependencies`) can't be copied as-is. Each one is translated into a plain `vim.pack.add` + `setup()` + `vim.keymap.set`.
- Plugin versions are pinned by the `vim.pack` lockfile, which is committed alongside the config.
