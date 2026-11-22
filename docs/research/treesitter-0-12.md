# Treesitter on Neovim 0.12

Research for issue #4. Checked on 2026-11-22 against Neovim v0.12.6 (Homebrew) and nvim-treesitter `main` at its 2026-11-21 HEAD.

## Answer

- **Plugin and branch:** use `nvim-treesitter/nvim-treesitter` on the **`main`** branch. It is now the repo's default branch, so `vim.pack.add({ 'https://github.com/nvim-treesitter/nvim-treesitter' })` gets it without a `version`. You could pin `version = 'main'` to be explicit. `master` is **frozen/locked** and kept only for Nvim 0.11 users. Its last commit (2026-03-23) only lists support upper bounds. `main` is a full, incompatible rewrite. It has no `configs.setup{ highlight = … }` module system, no `ensure_installed` option and no lazy-loading.
- **What the plugin does now:** it installs, updates and removes parsers, ships queries (highlights, folds, indents, injections, locals), and has an experimental `indentexpr`. Turning features on is the user's job.
- **External tools:** `tar`, `curl`, **`tree-sitter-cli` ≥ 0.26.1** ("installed via your package manager, **not npm**") and a **C compiler**. On this machine: `brew install tree-sitter-cli` (0.27.2 bottled; not installed yet). The C compiler is `/usr/bin/cc` from the Xcode Command Line Tools, which is already present. `tar`/`curl` are in macOS.
- **Install:** `require('nvim-treesitter').install({ … })`. It is async and does nothing for parsers that are already installed, so it is safe to call on every startup. Add `:wait(300000)` to make it synchronous for bootstrapping. Parsers and queries go into `stdpath('data')/site` (`install_dir`), which is prepended to the runtimepath. `setup()` is optional.
- **Update:** `:TSUpdate` / `require('nvim-treesitter').update()`. The plugin only works with the parser revisions pinned in its `parsers.lua`, so **every plugin update must be followed by `:TSUpdate`**. With vim.pack, hook it on `PackChanged`:

  ```lua
  vim.api.nvim_create_autocmd('PackChanged', { callback = function(ev)
    local d = ev.data
    if d.spec.name == 'nvim-treesitter' and d.kind == 'update' then
      if not d.active then vim.cmd.packadd('nvim-treesitter') end
      vim.cmd('TSUpdate')
    end
  end })  -- must be registered before vim.pack.add()
  ```

## Native in 0.12 vs. per-filetype opt-in

| Feature | Provider | Enabled by default? |
|---|---|---|
| Highlighting | Neovim core, `vim.treesitter.start()` | **Only** for `lua`, `markdown` (new in 0.12), `help` (vimdoc) and `query`, through bundled `runtime/ftplugin/*.lua`. Every other filetype needs a `FileType` autocmd or `ftplugin/<ft>.lua` that calls `vim.treesitter.start()`. |
| Folding | Neovim core, `vim.treesitter.foldexpr()` | Off. Set `vim.wo[0][0].foldmethod='expr'` and `foldexpr='v:lua.vim.treesitter.foldexpr()'` per window in the same autocmd. (Bundled `ftplugin/lua.lua` sets foldexpr only.) |
| Indentation | **nvim-treesitter**, `require'nvim-treesitter'.indentexpr()` (**experimental**) | Off. Core has no treesitter indent. Set `vim.bo.indentexpr = "v:lua.require'nvim-treesitter'.indentexpr()"` per buffer. |
| Injections | Core | Automatic, provided the injected parser is installed. |
| Incremental selection | Core (new in 0.12): `an`/`in`/`]n`/`[n`/`]N`/`[N` in visual mode, `vim.treesitter.select()` | Built-in mappings, no setup. This replaces master's `incremental_selection` module. |

A generic enable pattern (what LazyVim does, `docs/reference/lazyvim/lua/lazyvim/plugins/treesitter.lua`): a single `FileType` autocmd that runs `pcall(vim.treesitter.start, ev.buf)` and sets fold/indent only when a parser for `vim.treesitter.language.get_lang(ft)` is available. LazyVim also uses `branch = "main"`.

Filetype→parser mapping: core maps `help`/`checkhealth` → `vimdoc`. nvim-treesitter's `plugin/filetypes.lua` registers the rest, so you don't need your own `language.register` calls: `gitconfig`→`git_config`, `gitrebase`→`git_rebase`, `jsonc`→`json` (there is no separate `jsonc` parser any more), `typescriptreact`→`tsx`, `javascriptreact`→`javascript`, `sh`→`bash`, `gitdiff`→`diff`.

## Parser list

All of these exist in `main`'s `parsers.lua`. All are tier 2 ("unstable": they track latest commits, not releases) except `python`, which is tier 1.

| Area | Parsers |
|---|---|
| git | `gitcommit`, `git_rebase`, `diff`, `gitignore`, `git_config` |
| json | `json` (also covers jsonc). Optional: `json5` |
| markdown | `markdown`, `markdown_inline` (`markdown` *requires* `markdown_inline`) |
| python | `python` |
| css / tailwind | `css`. **There is no tailwind parser.** Tailwind support comes from the LSP (tailwindcss-language-server), not treesitter. `scss` only if needed. |
| toml | `toml` |
| ts / js | `typescript`, `tsx`, `javascript`. Their query dependencies `ecma` and `jsx` are pulled in through `requires`. Recommended: `jsdoc` |
| yaml | `yaml` |
| lua | `lua`. Recommended: `luadoc`, `luap` (Lua patterns) |
| vim | `vim`, `vimdoc` |
| injection helpers (recommended) | `query`, `regex`, `bash`, `html` (markdown code blocks, gitcommit, etc.), `printf`, `comment` (optional) |

Neovim 0.12.6 bundles `c`, `lua`, `markdown`, `markdown_inline`, `query`, `vim` and `vimdoc` (`/opt/homebrew/lib/nvim/parser`). Still list them in `install{}`: nvim-treesitter installs its queries into `site/queries`, which takes precedence, and those queries are written against nvim-treesitter's pinned parser revisions. Installing the matching parsers next to them avoids query/parser mismatch errors.

## Sources

- nvim-treesitter `main` README: https://github.com/nvim-treesitter/nvim-treesitter/blob/main/README.md (requirements, install/update, feature enabling, "full, incompatible rewrite", master "locked")
- nvim-treesitter `master` README: https://github.com/nvim-treesitter/nvim-treesitter/blob/master/README.md ("frozen … backward compatibility only")
- GitHub API `repos/nvim-treesitter/nvim-treesitter`: `default_branch: main`, last `master` commit 2026-03-23, `main` active 2026-11-21. There is also a `feat/0.13` branch.
- `doc/nvim-treesitter.txt` (main): `:TSInstall`, `:TSUpdate`, `install()`/`update()`/`get_installed()`, tiers
- `lua/nvim-treesitter/parsers.lua` (main): parser names, `requires`, tiers
- `plugin/filetypes.lua` (main): filetype → parser registrations
- `CONTRIBUTING.md` (main): tier 1 = versioned releases + WASM artifacts
- Neovim 0.12.6 runtime: `doc/news.txt` (Markdown TS highlighting enabled; incremental selection), `ftplugin/{lua,markdown,help,query}.lua` (call `vim.treesitter.start()`), `lua/vim/treesitter/language.lua` (`ft_to_lang`), `:h PackChanged`
- `brew info tree-sitter-cli`: 0.27.2 bottled
