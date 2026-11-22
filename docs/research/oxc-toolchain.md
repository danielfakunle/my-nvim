# oxc toolchain: oxlint LSP and oxfmt coverage

Research for issue #3. Checked on 2026-11-22 against primary sources (oxc repo and website, nvim-lspconfig `master`, conform.nvim `master`, Homebrew core). Versions at the time: **oxlint 1.94.0**, **oxfmt 0.79.0** (both released 2026-11-16).

## TL;DR

- **oxlint**: stable (1.x). Runs as an LSP with `oxlint --lsp`. The nvim-lspconfig config is **`oxlint`**, so `vim.lsp.enable('oxlint')` is enough. It provides diagnostics (pull or push), `quickfix` code actions, a `source.fixAll.oxc` code action, and an `oxc.fixAll` command. lspconfig wraps that command as `:LspOxlintFixAll`. Homebrew has it as a native Rust binary.
- **oxfmt**: **beta** (0.x; beta announced 2026-02-24, with no stable release yet). It formats from stdin with `oxfmt --stdin-filepath <name>`. **conform.nvim ships `oxfmt`**, and it also ships an `oxlint` "formatter" that runs `oxlint --fix`. oxfmt formats JS/TS/JSX/TSX, JSON/JSONC/JSON5, CSS/SCSS/Less, **YAML, TOML, Markdown**, HTML, Vue and GraphQL natively. Svelte, Astro, MDX, Handlebars, Angular and MJML go through a Prettier that ships inside the npm package. The Homebrew `oxfmt` formula *is* that npm package and depends on node, so every feature works.
- **Prettier is no longer needed** for any web/config language in the question. The remaining caveats are below.

## (a) oxlint language server

| Item | Answer | Source |
|---|---|---|
| Command | `oxlint --lsp`. lspconfig prefers `<root>/node_modules/.bin/oxlint`, then `vp lint --lsp` (Vite+), then `oxlint` on PATH | [nvim-lspconfig `lsp/oxlint.lua`](https://github.com/neovim/nvim-lspconfig/blob/master/lsp/oxlint.lua); [oxc docs: linter editors](https://github.com/oxc-project/website/blob/main/src/docs/guide/usage/linter/editors.md) |
| lspconfig name | `oxlint`. The official docs say `vim.lsp.enable('oxlint')` | same |
| Filetypes | javascript, javascriptreact, typescript, typescriptreact, vue, svelte, astro | `lsp/oxlint.lua` |
| Root / config discovery | Root markers are `.oxlintrc.json`, `.oxlintrc.jsonc`, `oxlint.config.ts`, a `package.json` that mentions `oxlint`/`vite-plus`, or a `vite.config.ts` with a Vite+ `lint:` field. The server also supports nested configs (`disableNestedConfig`, `configPath`) | `lsp/oxlint.lua`; [oxc_language_server README](https://github.com/oxc-project/oxc/blob/main/crates/oxc_language_server/README.md) |
| Code actions | `quickfix` and `source.fixAll.oxc`. `fixKind` sets which level is offered (`safe_fix`, `safe_fix_or_suggestion` (the default), `dangerous_fix`, …, `all`) | oxc_language_server README; [LSP config reference](https://github.com/oxc-project/website/blob/main/src/docs/guide/usage/linter/generated-lsp-config.md) |
| Fix-all / fix on save | The workspace command `oxc.fixAll` with `{ uri }` applies safe fixes, and lspconfig's `on_attach` exposes it as `:LspOxlintFixAll`. On save, either run `vim.lsp.buf.code_action({ context = { only = { 'source.fixAll.oxc' } }, apply = true })` from a `BufWritePre` autocmd, or use conform's `oxlint` formatter (`oxlint --fix $FILENAME`, `stdin = false`) | README; `lsp/oxlint.lua`; [conform `formatters/oxlint.lua`](https://github.com/stevearc/conform.nvim/blob/master/lua/conform/formatters/oxlint.lua) |
| Diagnostics timing | Clients that support pull diagnostics (Neovim does) request diagnostics themselves; `run = onType/onSave` only affects push clients | LSP config reference |
| Type-aware linting | Stable as of 2026-07 and needs `tsgolint`. lspconfig sets `typeAware = true` automatically when `tsgolint` is installed and `.oxlintrc.json` mentions "typescript" | `lsp/oxlint.lua`; oxc blog `2026-07-22-type-aware-linting-stable.md` |
| Install | `brew install oxlint` installs a native Rust binary built from the `oxlint_v*` tag. `npm i -g oxlint` also works | [Homebrew `oxlint.rb`](https://github.com/Homebrew/homebrew-core/blob/main/Formula/o/oxlint.rb) |

Note: LazyVim's `extras/lang/typescript/oxc.lua` overrides `root_dir` and calls `on_dir` only when a marker is found, preferring the top-level config at the git root for monorepos. It also sets `fixKind = "all"`. The upstream lspconfig `root_dir` passes `vim.fs.dirname(nil)` when nothing matches. The LazyVim guard is worth copying so the server never attaches outside oxlint projects.

## (b) oxfmt

### Stability

- Alpha 2025-12-01, **beta 2026-02-24** (oxc blog `2026-02-24-oxfmt-beta.md`). There has been no stable announcement since, and releases are still `oxfmt_v0.x` (0.79.0 on 2026-11-16), shipping about weekly.
- It is Prettier-compatible: it uses Prettier's output as the baseline and runs Prettier's test suite; unexpected differences count as bugs. **The default `printWidth` is 100**, while Prettier's is 80. Prettier plugins and the `prettier` key in `package.json` are not supported, though import sorting, Tailwind class sorting and package.json sorting are built in ([formatter.md](https://github.com/oxc-project/website/blob/main/src/docs/guide/usage/formatter.md), [unsupported-features.md](https://github.com/oxc-project/website/blob/main/src/docs/guide/usage/formatter/unsupported-features.md)).

### CLI for stdin

`oxfmt --stdin-filepath <PATH>` reads stdin and picks the parser from the path. `-c/--config PATH` passes a config file explicitly. Otherwise oxfmt finds the nearest `.oxfmtrc.json` / `.oxfmtrc.jsonc` / `oxfmt.config.ts`, and with no config it falls back to defaults. CLI style flags such as `--no-semi` are intentionally unsupported; style options go in the config file ([generated-cli.md](https://github.com/oxc-project/website/blob/main/src/docs/guide/usage/formatter/generated-cli.md), [quickstart.md](https://github.com/oxc-project/website/blob/main/src/docs/guide/usage/formatter/quickstart.md)). `oxfmt --lsp` also exists and provides `textDocument/formatting`, with lspconfig name `oxfmt`.

### Language coverage

From [language-support.md](https://github.com/oxc-project/website/blob/main/src/docs/guide/usage/formatter/language-support.md):

| Language | oxfmt? | Engine |
|---|---|---|
| JavaScript / JSX | yes | native (Rust) |
| TypeScript / TSX | yes | native |
| JSON / JSONC / JSON5 | yes | native (also recognises `.babelrc`, `.swcrc`, …) |
| CSS / SCSS / Less | yes | native |
| YAML | yes | native |
| TOML | yes | native (Prettier itself needs a plugin for TOML) |
| Markdown | yes | native |
| HTML | yes | native |
| Vue | yes | native |
| GraphQL | yes | native |
| MDX, Handlebars, Angular templates, MJML | yes | bundled Prettier (needs Node; included in the npm package) |
| Svelte | yes | bundled Prettier; needs the project-local `svelte` package and the `svelte` config option |
| Astro | yes | bundled Prettier; needs `@astrojs/compiler-rs` and the `astro` config option |

The **standalone GitHub-release binary** skips the Prettier-backed formats, `oxfmt.config.ts`, Tailwind sorting and LSP mode. The Homebrew formula is *not* that binary: it `npm install`s the `oxfmt` npm tarball and `depends_on "node"`, so `brew install oxfmt` has every feature ([Homebrew `oxfmt.rb`](https://github.com/Homebrew/homebrew-core/blob/main/Formula/o/oxfmt.rb)).

### conform.nvim

conform ships **`oxfmt`** ([`formatters/oxfmt.lua`](https://github.com/stevearc/conform.nvim/blob/master/lua/conform/formatters/oxfmt.lua)):

```lua
command = util.from_node_modules("oxfmt"),   -- project-local first, then PATH
args = { "--stdin-filepath", "$FILENAME" },
stdin = true,
cwd = util.root_file({ ".oxfmtrc.json", ".oxfmtrc.jsonc", "oxfmt.config.ts", "vite.config.ts", "vite.config.js" }),
```

It has no `require_cwd`, so it also formats files outside oxfmt projects, using defaults. The official oxc editor docs show conform with `formatters_by_ft = { javascript = { "oxfmt" }, … }`. conform also ships `oxlint` (see (a)) and `prettier`/`prettierd`/`biome`/`dprint`/`taplo`/`tombi`/`yamlfmt`.

## Where prettier or other tools are still needed

- **Not for any language listed in the question.** JS/TS/JSX/TSX, JSON/JSONC, CSS, Markdown, YAML and TOML are all formatted natively by oxfmt, so no separate Prettier install is needed. A `taplo`/`tombi` formatter for TOML and `yamlfmt` for YAML are also unnecessary unless you prefer their style.
- **Svelte / Astro**: these work only when the project has the extra packages installed and the option enabled. Otherwise fall back to Prettier with the plugin, or leave them unformatted.
- **Projects that depend on Prettier plugins** (other than the built-in import/Tailwind/package.json sorting), or on `experimentalTernaries` or a `prettier` key in `package.json`, need Prettier in that project.
- **Projects whose config is a `.prettierrc`** keep Prettier's 80-column default unless migrated (`oxfmt --migrate prettier`). Running oxfmt on someone else's Prettier repo can therefore reflow lines to 100 columns, so consider gating oxfmt on an oxfmt config, or falling back to prettier when a Prettier config exists.
- **Linting outside JS/TS/Vue/Svelte/Astro**: oxlint lints none of JSON, CSS, Markdown, YAML or TOML; those need other tools or the language servers' own diagnostics.
- **JS-plugin ESLint rules** (oxlint JS plugins, alpha 2026-03) are not covered by this research. Whether the native Homebrew `oxlint` runs them is unverified; the npm package is the documented path.

## Suggested shape for this config (input to #10 / #11)

- `vim.lsp.enable('oxlint')` with a guarded `root_dir` (LazyVim-style) and `fixKind` set as desired. Fix on save goes through the `source.fixAll.oxc` code action or conform's `oxlint`.
- conform `formatters_by_ft` uses `oxfmt` for javascript, javascriptreact, typescript, typescriptreact, json, jsonc, json5, css, scss, less, html, vue, graphql, markdown, yaml and toml. Leave the `oxfmt` LSP disabled so formatting has a single owner, as LazyVim does.
- Install both with `brew install oxlint oxfmt` (no mason).
