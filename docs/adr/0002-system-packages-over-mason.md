# External tools come from system packages, not mason

LSP servers, formatters, linters and CLIs (the **external tools**) are installed with system package managers (brew, npm, uv), and the config only expects them to be on `PATH`. LazyVim uses mason.nvim to install them from inside Neovim. We skipped mason because a plugin whose only job is installing other tools works against the minimal, builtins-first aim, and because the same binaries are often wanted outside the editor too.

## Consequences

- A fresh machine needs those tools installed before the language features work. The config documents what it expects (health check / README) instead of installing anything.
- A missing tool must fail quietly: no LSP attaches, or no formatter runs. It must never throw errors at startup.
- Later narrowed to brew only, by the external tool inventory ([#7](https://github.com/danielfakunle/my-nvim/issues/7)): every tool the config expects has a Homebrew formula or cask.
