# vim.pack mechanics and plugin-backed smoke tests

Research for issue #5. Checked against Neovim **v0.12.6** (Homebrew) on 2026-11-22.

Sources:

- `:h vim.pack` = `$VIMRUNTIME/doc/pack.txt` (section "Plugin manager")
- `$VIMRUNTIME/lua/vim/pack.lua` (the implementation; line numbers are from 0.12.6)
- `:h news-0.12` = `$VIMRUNTIME/doc/news.txt` ("Built-in plugin manager: vim.pack")
- `:h --clean`, `:h $NVIM_APPNAME` = `$VIMRUNTIME/doc/starting.txt`
- blink.cmp: `v1` branch `doc/installation.md`, `doc/configuration/fuzzy.md`,
  `lua/blink/cmp/fuzzy/download/{init,files}.lua`; `main` branch `README.md`,
  `UPGRADE.md`, `doc/installation.md`, `lua/blink/cmp/init.lua`
- `deps/mini.nvim/lua/mini/test.lua` (how the child is spawned)
- Throwaway experiments, run with all four `XDG_*_HOME` pointed at a temp dir (results below as **[exp]**)

## 1. `vim.pack.add()` spec

```lua
vim.pack.add({
  'https://github.com/user/plugin1',                       -- string = src, default branch
  { src = 'https://github.com/user/generic', name = 'p2' }, -- name = directory name
  { src = '...', version = vim.version.range('1') },        -- greatest semver tag in range
  { src = '...', version = 'main' },                        -- branch, tag or commit hash
}, { confirm = true, load = nil })
```

- `vim.pack.Spec` fields: `src` (anything `git clone` accepts), `name` (default: repo name;
  used as the directory name), `version` (`nil` = default branch; string = branch/tag/commit;
  `vim.version.range()` = greatest matching semver tag), `data` (arbitrary, passed to events). (pack.txt)
- Tags must look like `v1.2.3` / `1.2.3`; `v1` or `1.2` aren't semver to vim.pack. (pack.txt)
- Install is a parallel blobless `git clone --no-checkout --filter=blob:none` then `checkout`;
  `add()` blocks until all installs finish. Requires a `git` executable. (pack.lua:277-288, pack.txt)
- If the plugin already exists on disk, **`add()` does not check its revision** and does no git
  I/O at all (only if `src` changed is it deleted and re-cloned). Use `vim.pack.update()` to sync.
  Adding the same plugin twice in a session is a no-op (first spec wins). (pack.txt `add()` notes)
- `opts.confirm` (default `true`) shows a "These plugins will be installed" prompt.
  **[exp]** Under `--headless` the prompt is printed and auto-accepted (`confirm()` returns the
  default choice), so headless installs don't hang.
- `opts.load`: default is `false` while `init.lua` is being sourced (`vim.v.vim_did_init == 0`)
  and `true` afterwards. `false` = `:packadd!` (add to 'runtimepath' only; startup's normal
  plugin-loading step then sources `plugin/` and `ftdetect/`). `true` = `:packadd`, plus
  `after/plugin/**` is sourced manually when `vim_did_enter == 1`. A function takes full control
  of loading. (pack.lua:793-820, pack.lua:1006)
- Plugin Lua is `require`-able right after `add()` returns (pack.txt example). 0.12 also stopped
  `:packadd` from invalidating the Lua package-path cache, so interleaving many `add()` calls
  with other code is cheap. (news.txt)

## 2. Where plugins land; load order

- Install dir (`vim.pack-directory`): `stdpath('data')/site/pack/core/opt/<name>`,
  i.e. `~/.local/share/nvim/site/pack/core/opt/` by default. (pack.lua:227-229)
- Everything is an `opt` package, so nothing loads unless `vim.pack.add()` runs for it.
  vim.pack assumes it owns that whole directory.
- Load order = order of `vim.pack.add()` calls / list entries (each gets `:packadd`ed in order).
  There is no dependency resolution and no lazy-loading: put dependencies earlier in the list.
  Lazy-loading = calling `vim.pack.add()` later (in an autocmd, for example).
- The `site` dir must be on 'packpath'. Normally it is, but **`--clean` drops it** (and the config
  dir) from 'packpath', even though `stdpath()` still points at the XDG dirs. **[exp]** confirmed.

## 3. Lockfile

- Name/location: `stdpath('config')/nvim-pack-lock.json`, so `nvim/nvim-pack-lock.json` in this
  repo (via the `~/.config/nvim` symlink). (pack.lua:231-233)
- **Commit it.** The docs say to treat it as part of the config. On the **first `vim.pack` call
  of a session** (any function, not just `add`), every plugin that's in the lockfile but missing
  on disk is installed **at the lockfile `rev`**, not at the spec's `version`. Corrupted entries
  for installed plugins get repaired. (pack.txt; `lock_sync`, pack.lua:864-950)
- Format (sorted keys, 2-space JSON), **[exp]**:
  ```json
  { "plugins": { "blink.cmp": { "rev": "78336bc…", "src": "https://github.com/saghen/blink.cmp",
                                "version": "1.0.0 - 2.0.0" } } }
  ```
- `add()` rewrites it only when a plugin is newly installed or its `version` spec changed.
  **[exp]** A normal startup with unchanged specs (including a `vim.version.range` version)
  left the file's mtime unchanged, so tests that source the config won't dirty the repo.
- Don't edit it by hand.

## 4. Update workflow

- `vim.pack.update()` fetches, then opens a confirmation buffer in a new tabpage (`]]`/`[[` to
  navigate, `gO` outline, `K` hover, `gra` code actions). Use `:write` to apply or `:quit` to discard.
  Then `:restart`. Applied updates are logged to `stdpath('log')/nvim-pack.log`. (pack.txt)
- Options: `force = true` applies without the buffer, `offline = true` skips fetching, and
  `target = 'lockfile'` checks out the lockfile revs (for reverting or syncing machines).
- Revert: `git checkout HEAD -- nvim/nvim-pack-lock.json`, `:restart`, then
  `vim.pack.update(nil, { offline = true, target = 'lockfile' })`.
- Freeze: set `version` to the lockfile `rev`. Switch version or src: edit the spec, `:restart`,
  then `vim.pack.update({ name })`.
- Remove: delete the spec, `:restart`, then `vim.pack.del({ name })`. vim.pack never deletes
  plugins that are merely un-`add`ed. Find them with
  `vim.iter(vim.pack.get()):filter(function(x) return not x.active end)`.
- `update()` doesn't follow a changed default branch (master to main). To fix that, `del` + `add`.
- **[exp]** Drift check: checking blink.cmp out at `v1.9.0` and then running
  `vim.pack.update(nil, { target = 'lockfile', force = true })` restored `v1.10.2` (the lockfile rev).
  With `offline = true` it also worked, since the rev was already in the local clone.

## 5. PackChanged hooks (build steps)

- Events: `PackChangedPre` and `PackChanged`, with `ev.data = { kind = 'install'|'update'|'delete',
  spec, path, active }`; `pattern` is the plugin path. (pack.txt, pack.lua:487-491)
- **On `install`, the event fires before the plugin is loaded** (**[exp]** `active=false`). A
  hook that needs the plugin's own code must `vim.cmd.packadd(name)` first.
- The autocmd must be created **before the first `vim.pack.add()`** (before the *very first*
  vim.pack call if lockfile-driven installs should trigger it too). (pack.txt)

```lua
vim.api.nvim_create_autocmd('PackChanged', {
  callback = function(ev)
    local name, kind = ev.data.spec.name, ev.data.kind
    if name == 'some-plugin' and (kind == 'install' or kind == 'update') then
      vim.system({ 'make' }, { cwd = ev.data.path }):wait()
    end
  end,
})
vim.pack.add({ ... })
```

### blink.cmp specifically

- **Stable is v1** (latest tag `v1.10.2` on 2026-11-22; no `v2.*` tag exists yet). `main` is V2:
  it needs `saghen/blink.lib` and Neovim 0.12+, and builds with `require('blink.cmp').build():pwait()`,
  which is `cargo build --release` (Rust toolchain). V2 also removed `fuzzy.prebuilt_binaries`
  in favour of an explicit `require('blink.cmp').download({...}):pwait()`. (main `UPGRADE.md`,
  `lua/blink/cmp/init.lua`)
- Recommended: **`{ src = 'https://github.com/saghen/blink.cmp', version = vim.version.range('1') }`**.
  vim.pack then checks out the greatest `v1.x.y` tag, and **v1 downloads the prebuilt fuzzy
  binary itself on `setup()`** when HEAD is on a release tag (using `curl` and `git`). **No
  PackChanged hook is needed.** (v1 `doc/configuration/fuzzy.md`, `fuzzy/download/init.lua`)
- **[exp]** The binary lands inside the plugin dir:
  `…/pack/core/opt/blink.cmp/target/release/libblink_cmp_fuzzy.dylib` (+ `.sha256`, `version`).
  After that, `setup()` loads the Rust matcher fully offline (checked with network blocked).
  After a vim.pack update to a newer tag, the `version` file no longer matches, and the next
  `setup()` re-downloads.
- If V2 is adopted later, add a PackChanged hook on `blink.cmp` install/update that
  `packadd`s it and runs `require('blink.cmp').build():pwait()` (or `.download(...)`), and add
  `blink.lib` before it in the `add()` list.

## 6. Loading the real config + plugins in the mini.test child (offline, deterministic)

Facts that shape the design:

- The child is spawned with `vim.fn.jobstart(args)` (mini/test.lua:1149), so it **inherits the
  parent's environment**, including `vim.env.*` set in the parent's `minimal_init.lua`.
- `--clean` keeps `stdpath()` on `$XDG_*` but removes `stdpath('data')/site` from 'packpath', so
  the child has to prepend it explicitly.
- `stdpath('config')` decides which lockfile is read. Pointing it at the repo's `nvim/` means the
  tests use the committed lockfile.
- With all plugins present on disk, `vim.pack.add()` makes **no git calls**. **[exp]** Sourcing
  the config in a `--clean` child with `HTTPS_PROXY` pointed at a dead port loaded every plugin
  (`active = true`) and left the lockfile untouched.
- A bare `vim.pack.get()` under `--clean` installs every lockfile plugin at its locked rev
  (**[exp]** confirmed), but it doesn't run config-defined PackChanged hooks. Sourcing the config
  for the pre-install does run them.

Recommended setup:

1. **Isolated XDG tree under `deps/`** (already gitignored and wiped by `make clean`):
   - `XDG_DATA_HOME=deps/xdg/data`: plugins in `deps/xdg/data/nvim/site/pack/core/opt/`
   - `XDG_STATE_HOME=deps/xdg/state`, `XDG_CACHE_HOME=deps/xdg/cache`: logs and shada stay out of `~`
   - `XDG_CONFIG_HOME=deps/xdg/config` with a symlink `deps/xdg/config/nvim -> ../../../nvim`,
     so `stdpath('config')` resolves to the repo's `nvim/` and its committed lockfile.
     (Setting `XDG_CONFIG_HOME` to the repo root would also work, because the dir is literally
     `nvim/`. But git, which vim.pack runs as a subprocess, would then read `<repo>/git/config`
     as its XDG config. The symlink keeps that contained.
     `NVIM_APPNAME` can't help: it must be a relative name.)
2. **`scripts/minimal_init.lua`**: set those `vim.env.XDG_*` values (absolute paths from
   `getcwd()`) in the parent branch before any child spawns. In every process, run
   `vim.opt.packpath:prepend(vim.fn.stdpath('data') .. '/site')`. Optionally set
   `vim.env.GIT_TERMINAL_PROMPT = '0'`.
3. **`make install` pre-install step** (needs network; idempotent):
   ```make
   nvim --headless --clean -u scripts/minimal_init.lua \
     -c 'luafile nvim/init.lua' \
     -c "lua vim.pack.update(nil, { target = 'lockfile', force = true })" \
     -c "lua require('blink.cmp').setup({}); vim.wait(60000, function() return pcall(require, 'blink.cmp.fuzzy.rust') end, 200)" \
     -c 'qa'
   ```
   The first vim.pack call installs missing plugins at their lockfile revs, with config hooks
   registered. `update(target = 'lockfile')` re-pins any plugin that drifted. The blink line
   pre-fetches the prebuilt binary so tests never download it. (Once the config itself calls
   `require('blink.cmp').setup()`, that line can be just the `vim.wait`.)
4. **In tests**: `child.restart({ '--clean', '-u', 'scripts/minimal_init.lua' })`, then
   `child.cmd('luafile nvim/init.lua')`. Since `vim_did_init == 1` at that point, `add()`
   defaults to `load = true`, so `plugin/` and `after/plugin/` scripts are sourced immediately.
   Smoke-assert with `vim.pack.get(nil, { info = false })` (every plugin `active`) and a
   `require()` of each plugin.
5. **Determinism guard (optional)**: a test can compare `vim.pack.get(nil, {info=false})[i].rev`
   against the lockfile, or run `vim.pack.update(nil, { target = 'lockfile', force = true,
   offline = true })` in the child. It's network-free and fixes drift if the rev is local.
   If plugins are missing the child would try to clone. Make that fail fast and clearly (for
   example, the smoke test asserts the pack dir exists and reports "run `make install`").

## Surprises worth carrying to other tickets

- **`--clean` silently drops the vim.pack directory from 'packpath'.** Any harness or ticket that
  assumes `--clean` + XDG override "just works" needs the explicit `packpath:prepend`.
- **blink.cmp `main` is V2 (cargo-built, needs `blink.lib`).** Pin `version = vim.version.range('1')`
  to keep prebuilt binaries and no Rust toolchain. An unpinned `'https://github.com/saghen/blink.cmp'`
  would track V2 `main`.
- **Lockfile installs happen on the first vim.pack call, at locked revs**, and ignore `version`.
  `version` matters only for fresh `add()`s and for `update()`.
- PackChanged `install` fires before the plugin is loaded; hooks must `packadd` first.
- `vim.pack` is still labelled experimental in 0.12 docs.
