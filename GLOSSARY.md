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
