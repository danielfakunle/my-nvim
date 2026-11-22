# TypeScript native LSP (tsgo → `tsc --lsp`) in Neovim 0.12

Research for issue #2. Checked on 2026-11-22 against primary sources (linked inline).

## TL;DR

- **tsgo is no longer a separate thing.** The Go port shipped as **TypeScript 7.0** on 2026-07-08. The binary is
  now plain `tsc` from the `typescript` npm package, currently **7.0.2** (`latest`); 7.1.0-beta is out (2026-10-20).
  `@typescript/native-preview` / `tsgo` is frozen at `7.0.0-dev.20260707.2`, so don't install it.
- **Launch:** `tsc --lsp --stdio`.
- **nvim-lspconfig config name:** `tsc` (added 2026-08-12, #4493). `tsgo` is still there but deprecated: it's an
  alias of `tsc` that emits a deprecation warning (removal planned for lspconfig 3.0.0).
- **Install (no mason):** `brew install typescript` (the formula is stable 7.0.2 and bottled) or
  `npm i -g typescript`. lspconfig prefers a project-local `node_modules/.bin/tsc` when it is ≥ 7 and falls back
  to the one on `$PATH`.
- **Daily-use gaps vs vtsls:** no **refactor** code actions (extract function/constant, move to file, etc.), no
  tsserver plugins (Vue/Svelte/Astro/Angular/MDX still need TS 6 + vtsls/Volar in 7.0), and **rename-file** needs
  a client that sends `workspace/willRenameFiles` (core Neovim doesn't; that's true for vtsls too).
- **Recommendation:** use `tsc` as the TS/JS server (enable lspconfig's `tsc`, install with brew). Keep vtsls as an
  opt-in fallback only if refactors or framework plugins turn out to matter.

## Status

| Fact | Source |
|---|---|
| TS 7.0 GA on 2026-07-08; `npm install -D typescript` gives the native `tsc`; "Your favorite code editor should easily support TypeScript 7 with its new support for the language server protocol (LSP)" | [Announcing TypeScript 7.0](https://devblogs.microsoft.com/typescript/announcing-typescript-7-0/) |
| Missing beta features (semantic highlighting, sort imports, remove unused imports) shipped in 7.0. Auto-imports, inlay hints, code lenses, go-to-source-definition, and JSX linked editing / tag completion are present | same post, "Editor Experience" |
| npm dist-tags: `latest` 7.0.2, `beta` 7.1.0-beta, `next` nightly 7.1.0-dev | `https://registry.npmjs.org/typescript` |
| `@typescript/native-preview` latest is `7.0.0-dev.20260707.2` (last published 2026-07-07). Nightlies moved to `typescript@next` | registry + 7.0 post, "Nightly Builds" section |
| typescript-go repo is closed and will be archived; "For TypeScript 7.0 RC and later, the command name is `tsc`." Its README still says LSP is "in progress, nearly all features implemented" (stale staging-repo table) | [typescript-go README](https://github.com/microsoft/typescript-go/blob/main/README.md) |
| Development continues in `microsoft/TypeScript`, with Go sources under `tsc/internal/` | [microsoft/TypeScript tsc/internal/lsp/server.go](https://github.com/microsoft/TypeScript/blob/main/tsc/internal/lsp/server.go) |
| Homebrew: `typescript: stable 7.0.2 (bottled)`, alias `tsc` | `brew info typescript` (local, 2026-11-22) |

## Neovim wiring

nvim-lspconfig [`lsp/tsc.lua`](https://github.com/neovim/nvim-lspconfig/blob/master/lsp/tsc.lua) (commits
`033492b` feat: tsc #4493, `bcf945a` enable CodeLens #4501, `3fc5c45` skip binaries without `--lsp` #4505):

- `cmd`: `{ <bin>, '--lsp', '--stdio' }`, where `<bin>` is resolved per root.
- **Binary resolution:** checks `<root>/node_modules/.bin/tsc`, then `tsc` on PATH, then
  `<root>/node_modules/.bin/tsgo`, then `tsgo`. It takes the first that runs `--version` with major ≥ 7 and caches
  it per root. If none qualify it warns `tsc: no binary supporting --lsp found (requires TypeScript 7.0+)` and
  doesn't attach. So a project pinned to TS 5/6 still gets the global TS 7 server (with TS 7 semantics: 6.0
  deprecations become hard errors, e.g. `baseUrl` and `moduleResolution: node`).
- `filetypes`: `javascript`, `javascriptreact`, `typescript`, `typescriptreact`.
- **root_dir:** nearest lockfile (`package-lock.json`, `yarn.lock`, `pnpm-lock.yaml`, `bun.lock[b]`) or `.git`,
  with equal priority on 0.11.3+. It bails out for Deno (when `deno.json`/`deno.lock` is closer) and otherwise falls
  back to cwd. One server per repo root covers a monorepo: the server finds the right `tsconfig.json`/`jsconfig.json`
  for each package.
- **settings:** under the `['js/ts']` namespace, for example `inlayHints.{parameterNames,parameterTypes,variableTypes,
  propertyDeclarationTypes,functionLikeReturnTypes,enumMemberValues}` and `referencesCodeLens` /
  `implementationsCodeLens`. lspconfig turns them all on by default. LazyVim's `tsc` extra turns off `variableTypes`
  and `functionLikeReturnTypes` hints (`docs/reference/lazyvim/lua/lazyvim/plugins/extras/lang/typescript/tsc.lua`).

Minimal config for this repo:

```lua
vim.lsp.enable('tsc') -- needs nvim-lspconfig (for lsp/tsc.lua) on the runtimepath
```

If you'd rather not depend on lspconfig, `lsp/tsc.lua` is about 100 self-contained lines and can be vendored into
`nvim/lsp/tsc.lua`.

LazyVim (reference checkout, 2026-11-21) still defaults to **vtsls**. It offers `tsc` as an extra
(`vim.g.lazyvim_ts_lsp = "tsc"`) and maps the old `tsgo` extra to `tsc`
(`lua/lazyvim/plugins/extras/lang/typescript/init.lua`, `lua/lazyvim/util/plugin.lua:32`).

## Feature check vs vtsls

The server capabilities come from `handleInitialize` in
[`tsc/internal/lsp/server.go`](https://github.com/microsoft/TypeScript/blob/main/tsc/internal/lsp/server.go):

| Feature | tsc 7 | Notes |
|---|---|---|
| Hover, definition, type definition, implementation, references, document/workspace symbols, highlight, folding, selection range, call hierarchy, signature help, completion (+resolve) | ✅ | |
| Rename symbol (with prepareRename) | ✅ | |
| Inlay hints | ✅ | configured via `settings['js/ts'].inlayHints` |
| Code lens (references / implementations) | ✅ | |
| Semantic tokens (full + range) | ✅ | new in 7.0 GA |
| Formatting (document, range, on-type) | ✅ | |
| Linked editing (JSX tags) | ✅ | |
| Pull diagnostics | ✅ | `DiagnosticProvider`, which Neovim 0.12 supports |
| Go to source definition | ✅ | experimental `CustomSourceDefinitionProvider`; needs a custom request, not core `gd` |
| Organize / sort / remove-unused imports, fix all | ✅ | code action kinds `source.organizeImports.ts`, `source.sortImports.ts`, `source.removeUnusedImports.ts`, `source.fixAll.ts` ([lsp.go](https://github.com/microsoft/TypeScript/blob/main/tsc/internal/lsp/lsproto/lsp.go)). Call with `vim.lsp.buf.code_action({ context = { only = { 'source.organizeImports.ts' } }, apply = true })` |
| Quick fixes | ✅ | `quickfix` kind |
| **Refactors** (extract function/constant/type, move to file, convert…) | ❌ | `supportedCodeActionKinds()` lists no `refactor.*` kinds. "Move to file" is tracked in [microsoft/TypeScript#63788](https://github.com/microsoft/TypeScript/issues/63788) (open). [typescript-go#3580](https://github.com/microsoft/typescript-go/issues/3580) reports no refactors at all |
| Update imports on file rename | ⚠️ | server supports `workspace/willRenameFiles` ([typescript-go#2244](https://github.com/microsoft/typescript-go/issues/2244), closed 2026-04-15). Open bug: panic for `import("./x.ts")` specifiers ([TypeScript#65505](https://github.com/microsoft/TypeScript/issues/65505)). **Neovim 0.12.6 core never sends it** (`protocol.lua` advertises `willRename = false`, and `vim.lsp.util.rename` doesn't request it), so you need a small helper or a file-explorer plugin that does (vtsls has the same dependency) |
| JS / JSX / TSX | ✅ | all four filetypes. JS/JSDoc inference was reworked in 7.0 (e.g. no `@enum`, no Closure function syntax; see 7.0 post "JavaScript Differences") |
| Monorepos / project references | ✅ | one server per repo root. Build mode and project references are done |
| tsserver plugins (Vue/Volar, Svelte, Astro, Angular, MDX, styled-components…) | ❌ in 7.0 | 7.0 post: "Projects using Vue, MDX, Astro, Svelte, and others will need to continue using TypeScript 6.0 for now." 7.1 beta adds **content mappers** (configured in `tsconfig.json` with `contentMappers`, run with `--runExternalCode`; the editor setting is `js/ts.contentMappers.enabled`), but the framework packages aren't published yet ([7.1 beta post](https://devblogs.microsoft.com/typescript/announcing-typescript-7-1-beta/)) |
| vtsls-specific commands (`typescript.goToSourceDefinition`, `typescript.findAllFileReferences`, `selectTypeScriptVersion`, …) | ❌ | none; there's no `workspace/executeCommand` handler for them |

## Gotchas

- **Name clash on PATH.** `tsc` is now TS 7 everywhere. A project that needs the TS 6 API (typescript-eslint, etc.)
  can alias `typescript` → `@typescript/typescript6`, which installs as `tsc6`. lspconfig then ignores that
  project's `node_modules/.bin/tsc` and uses the global TS 7 (7.0 post, "Running Side-by-Side").
- **Old tsconfigs error.** TS 7 makes 6.0 deprecations hard errors and changes defaults (`types: []`, `rootDir: ./`,
  `strict: true`), so older projects may show new diagnostics in the editor.
- **lspconfig's `bin_cache` is per root and only resolved once.** After upgrading `node_modules`, run `:lsp restart`
  (or restart Neovim) to re-detect the binary.

## Recommendation

Use **`tsc`** (lspconfig name `tsc`, installed with `brew install typescript`) as the only TS/JS server. Add an
organize-imports keymap built on the `source.organizeImports.ts` action. Leave out vtsls for now. Revisit it only if
(a) Vue/Svelte/Astro/Angular work comes up before TS 7.1 content mappers ship, or (b) extract/move refactors turn
out to be needed daily. For rename-file, write a small `workspace/willRenameFiles` helper (it's
server-agnostic), or rely on whichever file explorer the config adopts.
