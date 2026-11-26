# my-nvim

Personal Neovim config (Neovim 0.12, Lua) with a mini.test harness.

## Layout

- `nvim/` is the config itself, not a plugin `lua/` tree. `~/.config/nvim` symlinks to it, so every edit is live in the user's real editor.
- `deps/mini.nvim` is a gitignored clone, at the lockfile's mini.nvim revision, used only by the test runner and as LuaLS library. Treat it as read-only vendor code; `make install` creates it, `make clean` deletes it.
- `deps/xdg/` is the tests' isolated XDG tree: plugins at their `nvim/nvim-pack-lock.json` revisions, blink.cmp's fuzzy binary and the treesitter parsers, with `config/nvim` symlinked to `nvim/`. `make install_pack` (part of `make install`, needs the network) builds it. Tests never touch the network (a dead proxy blocks it), and `scripts/check_deps.lua` fails the run before any test when anything in `deps/` is missing or at the wrong revision.

## Worktrees

- Build work happens on a branch in its own worktree, never on `main` (the live editor).
- `main`'s history is linear. To merge, rebase the branch onto `main` in its worktree, re-run `make check`, then fast-forward from the main checkout: `git merge --ff-only <branch>`.
- Once that branch is merged into `main`, remove its worktree straight away, without being asked: `git worktree remove <path>`. Never pass `--force`; if the worktree has uncommitted or untracked changes, stop and ask.

## Commands

Run from the repo root (test paths resolve against cwd).

- `make check`: format, lint, typecheck, then test, in that order. This is the done-gate.
- `make test_file FILE=tests/test_foo.lua`: one test file.
- `make format_fix`: apply stylua (`make format` only checks).
- `make typecheck` checks from the repo root (`nvim`, `scripts`, `tests`; `deps` and `docs` are ignored), the same workspace the editor's LuaLS uses, so `"deps"` in `.luarc.json` resolves and plugin types are known. `make lint` covers `nvim scripts tests`.
- The hardcoded `/opt/homebrew/share/nvim/runtime` in `.luarc.json` is deliberate: it serves the editor's LuaLS. Leave it as is.

## Tests

- Files must match `tests/**/test_*.lua`; busted-style `describe`/`it`/`before_each` come from mini.test's emulation.
- Each test drives a child Neovim from `tests/helpers.lua`, started `--clean -u scripts/minimal_init.lua` (which applies `scripts/env.lua`: XDG vars, config on 'runtimepath', `deps/xdg` on 'packpath'; plus a dead proxy and no user git config). `new_clean_neovim()` loads nothing else; `new_config_neovim()` also sources `nvim/init.lua`, with `vim.lsp.rpc.start()`/`connect()` refusing real servers (in-process fakes still start). Feature tests go in `tests/test_<feature>.lua` and check wiring, not plugin behaviour.
- Every plugin needs an entry in `plugin_modules` in `tests/test_startup.lua`.
- The runner (`make test`, `make test_file`) starts from `scripts/test_init.lua`: `minimal_init.lua` plus mini.test. Children never load mini.test.

## Style

- stylua: 2 spaces, 120 cols, single quotes, always call parentheses, simple statements collapsed onto one line.
- New globals for tests or config go in `.luacheckrc` (`read_globals` / `globals`).

## Agent skills

### Issue tracker

GitHub Issues on `danielfakunle/my-nvim`, via the `gh` CLI. See `docs/agents/issue-tracker.md`.

### Triage labels

Default vocabulary (`needs-triage`, `needs-info`, `ready-for-agent`, `ready-for-human`, `wontfix`) as GitHub labels. See `docs/agents/triage-labels.md`.

### Domain docs

Single-context: root `GLOSSARY.md` + `docs/adr/`. See `docs/agents/domain.md`.
