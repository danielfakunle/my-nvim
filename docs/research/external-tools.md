# External tool inventory for the language features

Research for issue #7. Checked 2026-11-22 against nvim-lspconfig `master` (`lsp/*.lua`), each tool's own docs and changelogs, and the Homebrew formula API (`formulae.brew.sh/api/formula/<name>.json`). TypeScript's LSP and the oxc toolchain are out of scope; they have their own tickets.

Target: Neovim 0.12 (0.12.6 installed), with `vim.lsp.config()` + `vim.lsp.enable()` and nvim-lspconfig used only as server-definition data. No mason, so every binary has to be on `$PATH` from brew, npm or uv.

## Inventory

"Installed?" is what was on this machine's `$PATH` on 2026-11-22.

| Feature | lspconfig name | Binary | macOS install | Brew version | Installed? | Config the server needs |
|---|---|---|---|---|---|---|
| Python types / IDE | `ty` | `ty server` | `brew install ty` (or `uv tool install ty`) | 0.0.107 (beta) | no | none required; see [Python](#python-ty--ruff) |
| Python lint / format | `ruff` | `ruff server` | `brew install ruff` (or `uv tool install ruff`) | 0.17.6 | no | turn off `hoverProvider`; settings go under `init_options.settings` |
| Markdown | `marksman` | `marksman server` | `brew install marksman` (**deprecated**, see below) or the release binary | 2026-02-08 | no | none |
| Markdown rendering | (plugin) | none | treesitter parsers `markdown`, `markdown_inline` (optional: `html`, `latex`, `yaml`) | n/a | n/a | an icon provider (`mini.icons` or devicons) and a Nerd Font |
| Tailwind CSS | `tailwindcss` | `tailwindcss-language-server --stdio` | `brew install tailwindcss-language-server` (or `npm i -g @tailwindcss/language-server`) | 0.16.0 | no | see [Tailwind](#tailwind-css-lsp-only) |
| TOML | `tombi` (recommended) / `taplo` | `tombi lsp` / `taplo lsp stdio` | `brew install tombi` / `brew install taplo` | 1.11.3 / 0.10.0 | no | none; schemas are built in. See [TOML](#toml-tombi-over-taplo) |
| JSON | `jsonls` | `vscode-json-language-server --stdio` | `brew install vscode-langservers-extracted` (or `npm i -g vscode-langservers-extracted`) | 4.10.0 | no | **needs `json.schemas`** (SchemaStore.nvim) |
| YAML | `yamlls` | `yaml-language-server --stdio` | `brew install yaml-language-server` (or `npm i -g yaml-language-server`) | 2.0.0 | no | works out of the box via its built-in SchemaStore catalog |
| Lua (this config) | `lua_ls` | `lua-language-server` | `brew install lua-language-server` | 3.19.2 | **yes** | Neovim runtime library; the repo's `.luarc.json` already covers `nvim/` |
| Lua formatting | (conform `stylua`) | `stylua` | `brew install stylua` | 2.6.0 | **yes** | none |
| Git | none | `git` | ships with Xcode CLT, or `brew install git` | 2.56.1 | yes | treesitter parsers `git_config`, `gitcommit`, `git_rebase`, `gitignore`, `gitattributes` |
| lazygit (snacks) | (plugin) | `lazygit` | `brew install lazygit` | 0.66.3 | **yes** | none; snacks generates the theme and sets `os.editPreset = "nvim-remote"` |
| Picker grep (snacks) | (plugin) | `rg` | `brew install ripgrep` | 15.2.0 | **yes** | none |
| Picker files (snacks) | (plugin) | `fd` (falls back to `rg --files`, then `find`) | `brew install fd` | 10.5.2 | **yes** | none |
| Completion (blink.cmp) | (plugin) | prebuilt `libblink_cmp_fuzzy.dylib` (downloaded automatically) | none if pinned to a release tag; otherwise a Rust toolchain | v1.10.2 | n/a | see [blink.cmp](#blinkcmp) |
| Treesitter parsers | (plugin) | `tree-sitter` CLI + C compiler + `curl` + `tar` | `brew install tree-sitter-cli` (**not npm**); `cc` comes from the Xcode CLT | 0.27.2 | **no** (`cc` present: Apple clang 21) | needs ≥ 0.26.1 (nvim-treesitter `main`, from #4) |

Everything that isn't installed yet, in one command:

```sh
brew install ty ruff marksman tailwindcss-language-server tombi vscode-langservers-extracted yaml-language-server tree-sitter-cli
```

Sources: [lspconfig `lsp/`](https://github.com/neovim/nvim-lspconfig/tree/master/lsp) (`ty.lua`, `ruff.lua`, `marksman.lua`, `tailwindcss.lua`, `tombi.lua`, `taplo.lua`, `jsonls.lua`, `yamlls.lua`, `lua_ls.lua`, `emmylua_ls.lua`); Homebrew formula JSON for each name above; [snacks `picker/source/files.lua`](https://github.com/folke/snacks.nvim/blob/main/lua/snacks/picker/source/files.lua) (finder order `fd`/`fdfind` → `rg` → `find`); [snacks lazygit docs](https://github.com/folke/snacks.nvim/blob/main/docs/lazygit.md); [render-markdown README](https://github.com/MeanderingProgrammer/render-markdown.nvim#requirements); [nvim-treesitter README](https://github.com/nvim-treesitter/nvim-treesitter/blob/main/README.md#requirements).

Notes on the columns:

- `jsonls`, `yamlls` and `tailwindcss` in lspconfig prefer `<root>/node_modules/.bin/<server>` over the global one when it exists. A project-pinned server wins automatically.
- `yamlls`' lspconfig defaults already set `redhat.telemetry.enabled = false` and `yaml.format.enable = true`. They also force `documentFormattingProvider = true` in `on_init`. Overriding `settings.yaml` replaces those defaults, so merge with them rather than replacing them.
- `jsonls`' lspconfig default sets `init_options.provideFormatter = true`, so jsonls can format.

## Python: ty + ruff

**ty status.** ty is in beta: the README says "ty is currently in beta", and the latest release is 0.0.107 (2026-11-18). The lspconfig name is `ty`, with `cmd = { 'ty', 'server' }` and root markers `ty.toml`, `pyproject.toml`, `setup.py`, `setup.cfg`, `requirements.txt`, `.git`. ty's own [editor docs](https://github.com/astral-sh/ty/blob/main/docs/editors.md#neovim) recommend exactly `vim.lsp.config('ty', { settings = { ty = {...} } })` + `vim.lsp.enable('ty')`.

ty provides diagnostics (pull and push), definition/declaration/type-definition/implementation, references, symbols, completions with auto-import, code actions, rename, hover, inlay hints, signature help, document highlight, semantic tokens and folding. It does **not** format: its LSP feature table says "Use Ruff for formatting" ([language-server.md](https://github.com/astral-sh/ty/blob/main/docs/features/language-server.md)).

Useful ty settings ([editor-settings.md](https://github.com/astral-sh/ty/blob/main/docs/reference/editor-settings.md)), all under `settings.ty`:

- `diagnosticMode`: `openFilesOnly` (default), `workspace` or `off`.
- `inlayHints.variableTypes` and `inlayHints.callArgumentNames`.
- `completions.autoImport`.
- `configuration`: inline rule overrides.
- `experimental.useUv` (an init option).

ty finds the environment from `VIRTUAL_ENV`, then a `.venv` in the project root ([modules.md](https://github.com/astral-sh/ty/blob/main/docs/modules.md)), so no `pythonPath` plumbing is needed.

**ruff server.** This is the built-in LSP: beta in v0.4.5, stable since v0.5.3. lspconfig name `ruff`, `cmd = { 'ruff', 'server' }`. Ruff's settings go under **`init_options.settings`**, not `settings` ([ruff editors/setup](https://github.com/astral-sh/ruff/blob/main/docs/editors/setup.md#neovim)). Ruff's own docs now say: "For features like navigation and autocompletion, we recommend using the ty language server alongside Ruff" ([editors/index](https://github.com/astral-sh/ruff/blob/main/docs/editors/index.md)).

**Ownership split:**

| Capability | Owner | How |
|---|---|---|
| Hover | **ty** | Ruff's hover only shows rule docs on `# noqa` codes ([features](https://github.com/astral-sh/ruff/blob/main/docs/editors/features.md#hover)). Turn it off with `client.server_capabilities.hoverProvider = false` for `ruff` in `LspAttach` (the snippet in ruff's docs; LazyVim does the same). |
| Completion, navigation, rename, inlay hints, signature help, semantic tokens | **ty** | Ruff doesn't offer these |
| Type diagnostics | **ty** | |
| Lint diagnostics + quick fixes | **ruff** | |
| Organize imports | **ruff** | code action `source.organizeImports.ruff`, or conform `ruff_organize_imports` |
| Formatting | **ruff** | conform `ruff_fix`, `ruff_format`, `ruff_organize_imports` (ruff docs' conform snippet). ty has no formatter. |

Both servers report diagnostics, but for different things (types vs lint). Neither needs its diagnostics turned off. One known overlap: ruff's default `F821` (undefined name) and ty's `unresolved-reference` can flag the same symbol. If the duplicates bother you, drop `F821` in the project's ruff config.

## TOML: tombi over taplo

Recommendation: **tombi**.

| | tombi | taplo |
|---|---|---|
| Latest release | v1.11.3, 2026-11-16 | 0.10.0, 2025-05-23 (nothing for 18 months) |
| lspconfig | `tombi`: `{ 'tombi', 'lsp' }`, roots `tombi.toml`, `pyproject.toml`, `.git` | `taplo`: `{ 'taplo', 'lsp', 'stdio' }` |
| Brew | `tombi` 1.11.3 | `taplo` 0.10.0 (built with `--features lsp`) |
| Schemas | resolved in this order: `#:schema` directive (taplo-compatible) → `tombi.toml` → schemastore.org. A subset is **embedded in the binary** (e.g. `cargo.json`, `pyproject.json`), so it works offline | schemastore.org catalog |
| Extras | `pyproject.toml`/uv and Cargo workspace navigation + code actions; formatting that doesn't delete data in incomplete files; magic trailing comma | none |

Sources: [tombi "Differences from Taplo"](https://github.com/tombi-toml/tombi/blob/main/docs/src/routes/docs/reference/difference-taplo.mdx), [tombi JSON Schema](https://github.com/tombi-toml/tombi/blob/main/docs/src/routes/docs/json-schema.mdx), [tombi installation](https://github.com/tombi-toml/tombi/blob/main/docs/src/routes/docs/installation.mdx), GitHub releases API.

The pyproject/uv support fits the Python stack. Tombi's own editor page only lists VS Code and Zed, so the lspconfig definition is the Neovim path; it needs no settings. LazyVim's toml extra still uses taplo.

## JSON and YAML schemas

- **jsonls has no built-in schema catalog.** Without `json.schemas` it only validates documents that carry a `$schema` key ([vscode json server README](https://github.com/microsoft/vscode/blob/main/extensions/json-language-features/server/README.md)), so `package.json`, `tsconfig.json` and the rest go unvalidated. Fix it with [SchemaStore.nvim](https://github.com/b0o/SchemaStore.nvim) (one `vim.pack` plugin) and load it lazily in `before_init`, as LazyVim's json extra does:
  ```lua
  vim.lsp.config('jsonls', {
    before_init = function(_, config)
      config.settings.json.schemas = require('schemastore').json.schemas()
    end,
    settings = { json = { validate = { enable = true } } },
  })
  ```
- **yamlls works without a plugin.** `yaml.schemaStore.enable` defaults to `true` and fetches `https://www.schemastore.org/api/json/catalog.json` ([yaml-language-server README](https://github.com/redhat-developer/yaml-language-server#language-server-settings)). Add `yaml.schemas` (glob → URL) or a `# yaml-language-server: $schema=` modeline only for files the catalog doesn't cover. If you'd rather feed yamlls from SchemaStore.nvim too (pinned and offline), set `schemaStore = { enable = false, url = '' }`, the way LazyVim does. `keyOrdering` already defaults to `false`.
- yaml-language-server 2.0.0 is a new major version, but its breaking changes only touch packaging (ESM build, browser entry point), not the stdio CLI or settings ([CHANGELOG](https://github.com/redhat-developer/yaml-language-server/blob/main/CHANGELOG.md)).

## Tailwind CSS (LSP-only)

Tailwind has no treesitter parser, so all Tailwind support comes from this one server.

- **Binary:** `tailwindcss-language-server`, from brew or `npm i -g @tailwindcss/language-server`. lspconfig prefers a project-local `node_modules/.bin` copy.
- **Attach / root:** `workspace_required = true`. The root is found by looking for `tailwind.config.*`, `postcss.config.*`, a `package.json` that depends on `tailwindcss`, or `mix.lock`/`Gemfile.lock` mentioning tailwind, with **`.git` as a fallback** for v4 (which has no config file). So it attaches in any git repo for the listed filetypes and stays idle when it finds no Tailwind project.
- **Filetypes:** lspconfig's list is long (html, css/scss/less/postcss, js/ts/jsx/tsx, vue, svelte, astro, **markdown**, mdx, …). Consider dropping `markdown`, as LazyVim's tailwind extra does (`filetypes_exclude = { "markdown" }`), because of noise in notes.
- **Settings (`settings.tailwindCSS`):** lspconfig already sets `validate`, `lint.*`, `classAttributes` (`class`, `className`, `class:list`, `classList`, `ngClass`) and `includeLanguages`. To add:
  - `classFunctions = { 'cn', 'clsx', 'cva', 'tw' }`: regexes matched against function names. This is the supported way to get completions/hover/lint inside `cn(...)`, `clsx(...)` and tagged templates.
  - `experimental.configFile`: only when auto-detection fails. Point it at the v4 CSS entry point (e.g. `"src/styles/app.css"`) or a v3 config.
  - `experimental.classRegex` still exists but is no longer in the README ([README](https://github.com/tailwindlabs/tailwindcss-intellisense/blob/main/packages/vscode-tailwindcss/README.md), [CHANGELOG](https://github.com/tailwindlabs/tailwindcss-intellisense/blob/main/packages/vscode-tailwindcss/CHANGELOG.md): `classFunctions` added via #1258/#1272). Prefer `classFunctions`; use `classRegex` only for non-function patterns.
- **Capabilities:** lspconfig sets `workspace.didChangeWatchedFiles.dynamicRegistration = true` so the server notices config/CSS edits. Keep it when merging.
- **Colour swatches:** the server provides `textDocument/documentColor`, which Neovim 0.12 renders natively (`vim.lsp.document_color`). blink.cmp also has a built-in tailwind hack that colours the completion-menu kind icons (`lua/blink/cmp/sources/lsp/hacks/tailwind.lua`). No colorizer plugin is needed.

## Markdown

- **marksman: Homebrew deprecated the formula on 2026-11-10** ("needs end-of-life .NET 9") and will **disable it on 2027-11-10** ([formula](https://github.com/Homebrew/homebrew-core/blob/main/Formula/m/marksman.rb)). Upstream isn't archived (last push 2026-09-14), but its latest release is still `2026-02-08`. `brew install marksman` still works for now (it warns). The fallback is the self-contained `marksman-macos` binary from [GitHub releases](https://github.com/artempyanykh/marksman/releases), placed on `$PATH`. The lspconfig config needs no settings (`marksman server`; roots `.marksman.toml`, `.git`).
- **render-markdown.nvim** needs treesitter `markdown` + `markdown_inline` (optional: `html` to hide comments, `latex`, `yaml`), a Nerd Font, and an icon provider (`mini.icons` or `nvim-web-devicons`). There are no system binaries, except optional `pylatexenc`/`utftex` for LaTeX.

## Lua (this config)

Use `lua_ls`. It's already installed and is the same binary `make typecheck` runs against the repo's `.luarc.json`, so editor diagnostics and the done-gate stay consistent. lspconfig's `lua_ls.lua` documents the `on_init` pattern for the Neovim config: `runtime.version = 'LuaJIT'` and `workspace.library = { vim.env.VIMRUNTIME }`, applied only when the workspace has no `.luarc.json`. Here `.luarc.json` exists, so the server reads it directly.

`emmylua_ls` (brew 0.25.1, a Rust rewrite with lspconfig name `emmylua_ls`) is a viable alternative that also reads `.luarc.json`. It isn't worth switching while `make typecheck` uses LuaLS.

## blink.cmp

The latest release is **v1.10.2** (2026-04-04). On a release tag, blink downloads a prebuilt macOS `libblink_cmp_fuzzy.dylib` (needs `curl` + `git`). Off a tag it falls back to the Lua matcher with a warning, or you build it with a Rust toolchain ([fuzzy docs](https://github.com/Saghen/blink.cmp/blob/main/doc/configuration/fuzzy.md)).

**`main` has moved on** (2.x in development): it requires Neovim 0.12, adds a new dependency `saghen/blink.lib`, and its `vim.pack` snippet calls `require('blink.cmp').build():pwait()`, which builds from source and needs a Rust toolchain ([installation.md on main](https://github.com/Saghen/blink.cmp/blob/main/doc/installation.md)). With `vim.pack` and no Rust toolchain, pin it: `{ src = 'https://github.com/saghen/blink.cmp', version = vim.version.range('1.*') }`.

## Surprises worth carrying to other tickets

1. **marksman is deprecated in Homebrew** (disabled from 2027-11-10). The Markdown decision still stands, but its install path has a one-year clock on it.
2. **blink.cmp `main` ≠ v1**: pin `1.*` in `vim.pack` or accept a Rust toolchain + `blink.lib`.
3. **tree-sitter-cli isn't installed** and has to come from brew, not npm. A C compiler is already present (Xcode CLT, Apple clang 21).
4. **tombi, not taplo**: a departure from LazyVim's toml extra.
5. **jsonls needs SchemaStore.nvim** (one extra plugin); yamlls doesn't.
6. Every language server ticket #7 covers has a Homebrew formula, so the whole stack (except plugins) is `brew install …`. npm/uv are only fallbacks.
