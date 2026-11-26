# Features declare data; setup stays plain code

Each Feature module returns a table: its **Declaration** (the data it states about itself: its name, the heading of
its `:checkhealth config` section, and its external tools, servers, formatters, parsers and clue group labels) and,
where it has code to run, a `setup` function. Requiring the module does
nothing. The Feature list (`config/features.lua`) owns the ordered list of Features and the one piece of startup
code that applies Declarations: `vim.lsp.config` + `vim.lsp.enable` for the servers, formatter registration with the
formatting module, one treesitter install for every parser, then each Feature's `setup`. `:checkhealth config`, its
test and the scripts read the same Declarations, so the list of external tools, servers and parsers lives next to
the code that uses it instead of in hand-kept copies (the old tool table in `health.lua`, the parser list in
`treesitter.lua`).

`setup` stays plain code: `setup()` calls, keymaps, autocmds and anything else that has to run. Only data that was
already declarative moves into the Declaration. There's no lazy-loading, no `opts`/`keys`/`event` fields and no
spec system that turns data into calls, so ADR-0001 (built-in `vim.pack`, no lazy.nvim, every plugin loads at
startup) still holds. The Declaration fields are the closed list above, each applied by a few lines of the
Feature list, not a general plugin-spec format.

A Feature module may also export helpers on the same table for other modules to call (formatting's `register`,
treesitter's `has_query`, comments' `keywords`). The Feature list reads every Declaration field it finds, so a
helper's name must not be one of them (`name`, `tools`, `servers`, `formatters`, `parsers`, `clues`,
`setup`): formatting's per-buffer lookup is `formatters_for`, not `formatters`.

## Consequences

- A Declaration can be read without running the Feature or having its plugins on the runtimepath (the scripts read
  parsers from a bare `nvim -l`). Server configs therefore look up lspconfig's definitions when they run, not when
  the module is required.
- Order still matters and is the Feature list's order: a Feature's servers, formatters and `setup` run after every
  Feature before it.
- The move was expand-contract: old-style modules, which do their work when required, ran from the same list until
  every Feature was converted.
