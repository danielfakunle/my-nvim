# my-nvim

A personal Neovim 0.12+ configuration, inspired by LazyVim but leaning on Neovim builtins.

## Language

**Feature**:
A capability the config always provides (completion, AI, file explorer, a language's tooling). Never toggleable.
_Avoid_: Extra, module, plugin spec

**Language feature**:
The full tooling for one language: parser, LSP, formatter, linter and filetype settings.
_Avoid_: Lang extra, language pack

**External tool**:
A program a feature needs that the config expects on the system rather than installing itself (an LSP server, a formatter, lazygit).
_Avoid_: Dependency, Mason package

**Project tool**:
A program a feature uses only when the project provides it in its own dependencies (a project's formatter or linter), never expected on the system.
_Avoid_: Local tool, dev dependency

**Declaration**:
What a Feature states about itself as data (its name, the heading of its health section, and its external tools, servers, formatters, parsers and clue group labels), readable without running the Feature.
_Avoid_: Plugin spec, opts

**Feature list**:
The single ordered list of Features (`config/features.lua`): startup applies each Feature's Declaration and runs its setup in this order, and health and the scripts read it.
_Avoid_: Plugin list (that's `config.pack`'s), spec

**oxfmt rule**:
oxfmt by default; the project's own Prettier where the project has a nearer Prettier config and Prettier can format the filetype.
_Avoid_: Web format, web formatter

**Project detection**:
The facts about a buffer's project read from its files (nearest config, TypeScript version, monorepo root, installed project tools).
_Avoid_: Root (that's `util.root`'s LSP → git → cwd answer)
