# my-nvim

Personal Neovim config (Neovim 0.12, Lua) with a mini.test harness.

## Layout

- `nvim/` is the config itself, not a plugin `lua/` tree. `~/.config/nvim` symlinks to it, so every edit is live in the user's real editor.
- `deps/mini.nvim` is a gitignored clone used only by the test runner and as LuaLS library. Treat it as read-only vendor code; `make install` creates it, `make clean` deletes it.

## Commands

Run from the repo root (test paths resolve against cwd).

- `make check`: format, lint, typecheck, then test, in that order. This is the done-gate.
- `make test_file FILE=tests/test_foo.lua`: one test file.
- `make format_fix`: apply stylua (`make format` only checks).
- `make typecheck` covers `nvim/` only; `make lint` covers `nvim scripts tests`.
- The hardcoded `/opt/homebrew/share/nvim/runtime` in `.luarc.json` is deliberate: it serves the editor's LuaLS. Leave it as is.

## Tests

- Files must match `tests/**/test_*.lua`; busted-style `describe`/`it`/`before_each` come from mini.test's emulation.
- Each test drives a child Neovim from `tests/helpers.lua` (`new_clean_neovim()`), started `--clean -u scripts/minimal_init.lua`. The child does not load `nvim/init.lua`: a test of the config sources it into the child explicitly.
- `scripts/minimal_init.lua` sets up mini.test only in the headless parent (no UIs attached); the child gets just the runtimepath.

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
