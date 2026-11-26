-- :checkhealth config: the external tools each Feature expects on the system (see "External tools come from
-- system packages, not mason"), one section per Feature, in the Feature list's order. Tests never check these tools,
-- so this is the only place their presence is verified. Each Feature declares its tools (config/features.lua);
-- README.md's brew lines and tests/test_health.lua follow them.

local M = {}

-- A tool: [1] the executable; brew/cask the Homebrew formula or cask that installs it; version when
-- `<executable> --version` is cheap and safe (never starts a server; a Node script without it gets its Node checked
-- instead); optional when missing is fine (info, not a warning); project for a project tool (used from the
-- project's own dependencies, never looked for on the system); lsp/formatters the vim.lsp.config names and conform
-- formatters it runs; note what it's for.
-- LuaLS also sees this file through the deps/xdg/config/nvim symlink, so it counts every type here twice.
---@diagnostic disable-next-line: duplicate-doc-alias
---@alias config.health.Tool { [1]: string, brew?: string, cask?: string, version?: boolean, optional?: boolean, project?: boolean, lsp?: string[], formatters?: string[], note?: string }

-- The old tool table (expand-contract), by module, for the modules config.features still lists as old-style.
-- Converting a module moves its tools into its Declaration and deletes its entry here.
---@type table<string, { name: string, tools: config.health.Tool[] }>
local old_tools = {
  ['plugins.snacks_core'] = {
    name = 'Core',
    tools = {
      { 'git', version = true, note = 'gitsigns, git pickers, vim.pack' },
      { 'rg', brew = 'ripgrep', version = true, note = 'Snacks grep picker' },
      { 'fd', brew = 'fd', version = true, note = 'Snacks files picker' },
    },
  },
  ['plugins.treesitter'] = {
    name = 'Treesitter',
    tools = {
      { 'tree-sitter', brew = 'tree-sitter-cli', version = true, note = 'builds parsers' },
      { 'cc', version = true, note = 'C compiler for parsers (Xcode Command Line Tools)' },
    },
  },
  ['plugins.git'] = {
    name = 'Git',
    tools = {
      { 'lazygit', brew = 'lazygit', version = true },
      { 'gh', brew = 'gh', version = true, note = 'GitHub issue and PR pickers' },
    },
  },
  ['plugins.formatting'] = {
    name = 'Web formatting (JS/TS, JSON, YAML, TOML, CSS, HTML, Markdown)',
    tools = {
      { 'oxfmt', brew = 'oxfmt', version = true, formatters = { 'oxfmt' } },
      {
        'prettier',
        project = true,
        formatters = { 'prettier' },
        note = 'replaces oxfmt where the project has a Prettier config',
      },
    },
  },
  ['plugins.sidekick'] = {
    name = 'AI (sidekick)',
    tools = {
      { 'claude', cask = 'claude-code', version = true, optional = true, note = 'Claude Code' },
      { 'opencode', brew = 'opencode', version = true, optional = true },
    },
  },

  ['plugins.lang.shell'] = {
    name = 'Shell and fish',
    tools = {
      { 'shfmt', brew = 'shfmt', version = true, formatters = { 'shfmt' } },
      { 'fish_indent', brew = 'fish', version = true, formatters = { 'fish_indent' }, note = 'comes with fish' },
    },
  },
  ['plugins.lang.toml'] = {
    name = 'TOML',
    tools = { { 'tombi', brew = 'tombi', version = true, lsp = { 'tombi' } } },
  },
  ['plugins.lang.lua'] = {
    name = 'Lua',
    tools = {
      { 'lua-language-server', brew = 'lua-language-server', version = true, lsp = { 'lua_ls' } },
      { 'stylua', brew = 'stylua', version = true, formatters = { 'stylua' } },
    },
  },

  ['plugins.lang.json'] = {
    name = 'JSON',
    tools = { { 'vscode-json-language-server', brew = 'vscode-langservers-extracted', lsp = { 'jsonls' } } },
  },
  ['plugins.lang.yaml'] = {
    name = 'YAML',
    tools = { { 'yaml-language-server', brew = 'yaml-language-server', lsp = { 'yamlls' } } },
  },
  ['plugins.lang.markdown'] = {
    name = 'Markdown',
    tools = { { 'markdown-oxide', brew = 'markdown-oxide', version = true, lsp = { 'markdown_oxide' } } },
  },

  ['plugins.lang.typescript'] = {
    name = 'TypeScript/JavaScript',
    tools = {
      { 'tsc', brew = 'typescript', version = true, lsp = { 'tsc' }, note = 'TypeScript 7 language server' },
      { 'vtsls', brew = 'vtsls', version = true, lsp = { 'vtsls' }, note = 'projects on TypeScript < 7' },
      { 'oxlint', brew = 'oxlint', version = true, lsp = { 'oxlint' } },
      { 'vscode-eslint-language-server', brew = 'vscode-langservers-extracted', lsp = { 'eslint' } },
      { 'eslint', project = true, note = "the ESLint server uses the project's eslint" },
    },
  },
  ['plugins.lang.web'] = {
    name = 'CSS, HTML and Tailwind',
    tools = {
      { 'vscode-css-language-server', brew = 'vscode-langservers-extracted', lsp = { 'cssls' } },
      { 'vscode-html-language-server', brew = 'vscode-langservers-extracted', lsp = { 'html' } },
      { 'tailwindcss-language-server', brew = 'tailwindcss-language-server', lsp = { 'tailwindcss' } },
    },
  },
}

-- The report's sections, in the Feature list's order: a Feature's from its Declaration (none when it declares no
-- tools), an old-style module's from the old tool table. Tests replace this to report fake tools.
---@return { name: string, tools: config.health.Tool[] }[]
function M.sections()
  local sections = {}
  for _, entry in ipairs(require('config.features').list()) do
    local feature = entry.feature
    local section = feature and feature.tools and { name = assert(feature.name), tools = feature.tools }
      or not feature and old_tools[entry.module]
    if section then sections[#sections + 1] = section end
  end
  return sections
end

-- How long (ms) the probes may take, all together (they run at once): any still running then count as failed.
M.timeout = 3000

---@param text string?
local function first_line(text) return vim.trim(vim.split(text or '', '\n', { trimempty = true })[1] or '') end

---@param tool config.health.Tool
local function install_hint(tool)
  if tool.brew then return { ('brew install %s'):format(tool.brew) } end
  if tool.cask then return { ('brew install --cask %s'):format(tool.cask) } end
end

-- The Node a script runs on, from its shebang (`#!/path/to/node` or `#!/usr/bin/env node`), or nil for anything
-- else (a binary, another interpreter).
---@param exe string
---@return string?
local function node_of(exe)
  local path = vim.uv.fs_realpath(vim.fn.exepath(exe))
  local fd = path and io.open(path, 'rb')
  if not fd then return nil end
  local line = fd:read(256) or ''
  fd:close()
  local shebang = line:match('^#!([^\n]+)')
  if not shebang then return nil end
  local words = vim.split(vim.trim(shebang), '%s+')
  if vim.fs.basename(words[1]) == 'env' then
    return words[#words] == 'node' and 'node' or nil -- skips env's flags (`-S`)
  end
  return vim.fs.basename(words[1]) == 'node' and words[1] or nil
end

-- The command whose `--version` shows whether tool runs: the tool itself, or the Node a Node script runs on.
---@param tool config.health.Tool
---@return string[]?
local function probe(tool)
  if tool.project or vim.fn.executable(tool[1]) == 0 then return nil end
  if tool.version then return { tool[1], '--version' } end
  local node = node_of(tool[1])
  return node and { node, '--version' } or nil
end

---@param job vim.SystemObj
---@param deadline number vim.uv.hrtime() in ms by which every probe must have finished.
---@return string? version, string? failure
local function wait(job, deadline)
  -- On timeout wait() kills it and exits 124, or returns nil if a grandchild still holds its pipes.
  local result = job:wait(math.max(1, math.floor(deadline - vim.uv.hrtime() / 1e6)))
  if not result or result.code == 124 then return nil, 'timed out' end
  if result.code ~= 0 or result.signal ~= 0 then return nil, first_line(result.stderr) end
  local line = first_line(result.stdout) ~= '' and first_line(result.stdout) or first_line(result.stderr)
  return line:match('%d+%.%d+[%w%.%-]*') or line
end

---@param tool config.health.Tool
---@param cmd string[]? What probe() ran.
---@param job vim.SystemObj?
---@param deadline number See wait().
local function report(tool, cmd, job, deadline)
  local name = tool[1]
  local note = tool.note and (': ' .. tool.note) or ''

  if tool.project then
    vim.health.info(("`%s`: project tool, used from the project's node_modules, never the system%s"):format(name, note))
    return
  end

  if vim.fn.executable(name) == 0 then
    if tool.optional then
      -- info() takes no advice, so the hint goes inline.
      local hint = install_hint(tool)
      vim.health.info(('`%s` not found (optional)%s%s'):format(name, note, hint and (' (`' .. hint[1] .. '`)') or ''))
    else
      vim.health.warn(('`%s` not found%s'):format(name, note), install_hint(tool))
    end
    return
  end

  if not cmd or not job then
    vim.health.ok(('`%s` found%s'):format(name, note))
    return
  end

  local version, failure = wait(job, deadline)
  local node = cmd[1] ~= name
  if version then
    vim.health.ok(('`%s` %s%s'):format(name, node and ('found (Node ' .. version .. ')') or version, note))
    return
  end

  local what = node and ("its Node, `%s`, doesn't run"):format(cmd[1]) or ('`%s --version` failed'):format(name)
  local report_fn = tool.optional and vim.health.warn or vim.health.error
  report_fn(('`%s` is installed but %s%s'):format(name, what, failure ~= '' and (': ' .. failure) or ''))
end

function M.check()
  -- Start every probe at once, then report in order.
  local deadline = vim.uv.hrtime() / 1e6 + M.timeout
  ---@type table<config.health.Tool, { cmd: string[], job: vim.SystemObj }>
  local probes = {}
  local sections = M.sections()
  for _, section in ipairs(sections) do
    for _, tool in ipairs(section.tools) do
      local cmd = probe(tool)
      if cmd then
        local started, job = pcall(vim.system, cmd, { text = true })
        if started then probes[tool] = { cmd = cmd, job = job } end
      end
    end
  end

  for _, section in ipairs(sections) do
    vim.health.start(section.name)
    for _, tool in ipairs(section.tools) do
      local p = probes[tool]
      report(tool, p and p.cmd, p and p.job, deadline)
    end
  end
end

return M
