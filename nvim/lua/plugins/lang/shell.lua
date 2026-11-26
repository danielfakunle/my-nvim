-- Shell and fish: formatting only, no language server. shfmt reads .editorconfig.

---@type config.Feature
return {
  name = 'Shell and fish',
  tools = {
    { 'shfmt', brew = 'shfmt', version = true, formatters = { 'shfmt' } },
    { 'fish_indent', brew = 'fish', version = true, formatters = { 'fish_indent' }, note = 'comes with fish' },
  },
  formatters = { sh = { 'shfmt' }, bash = { 'shfmt' }, fish = { 'fish_indent' } },
  parsers = { 'bash', 'fish' },
}
