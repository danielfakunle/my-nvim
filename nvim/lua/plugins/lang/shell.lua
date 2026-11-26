-- Shell and fish: formatting only, no language server. External tools: `brew install shfmt` (reads .editorconfig);
-- fish_indent comes with fish.

require('plugins.formatting').register({ sh = { 'shfmt' }, bash = { 'shfmt' }, fish = { 'fish_indent' } })
