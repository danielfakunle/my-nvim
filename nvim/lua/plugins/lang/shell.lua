-- Shell and fish: formatting only, no language server. External tools: `brew install shfmt` (reads .editorconfig);
-- fish_indent comes with fish.

local formatters_by_ft = require('conform').formatters_by_ft
formatters_by_ft.sh = { 'shfmt' }
formatters_by_ft.bash = { 'shfmt' }
formatters_by_ft.fish = { 'fish_indent' }
