local expect = MiniTest.expect
local child = require('tests.helpers').new_config_neovim()

before_each(function() child.setup() end)

teardown(function() child.stop() end)

-- Temp dirs a test made, deleted after it even when an assertion fails.
local temp_dirs = {}

local function temp_dir()
  local dir = vim.fn.tempname()
  table.insert(temp_dirs, dir)
  return dir
end

after_each(function()
  for _, dir in ipairs(temp_dirs) do
    vim.fn.delete(dir, 'rf')
  end
  temp_dirs = {}
end)

-- The lines :checkhealth config writes. It reports whichever tools this machine has: tests never check those.
local function checkhealth()
  child.cmd('checkhealth config')
  return child.api.nvim_buf_get_lines(0, 0, -1, false)
end

-- An executable script at path.
local function script(path, lines)
  vim.fn.mkdir(vim.fs.dirname(path), 'p')
  vim.fn.writefile(lines, path)
  vim.fn.setfperm(path, 'rwxr-xr-x')
end

-- Fake Node scripts on the child's PATH: one on a Node that runs, one on a Node that doesn't, one via env.
local function fake_node_scripts()
  local dir = temp_dir()
  script(dir .. '/good/node', { '#!/bin/sh', 'echo v1.2.3' })
  script(dir .. '/bad/node', { '#!/bin/sh', 'echo "Library not loaded" >&2', 'exit 1' })
  script(dir .. '/bin/fake-node-ok', { '#!' .. dir .. '/good/node' })
  script(dir .. '/bin/fake-node-broken', { '#!' .. dir .. '/bad/node' })
  script(dir .. '/bin/fake-node-env', { '#!/usr/bin/env node' })
  script(dir .. '/bin/fake-hang', { '#!/bin/sh', 'sleep 5' })
  child.lua('vim.env.PATH = ... .. ":" .. vim.env.PATH', { dir .. '/bin:' .. dir .. '/good' })
  return dir
end

local function has_line(lines, pattern)
  return vim.iter(lines):any(function(line) return line:find(pattern) ~= nil end)
end

-- Replace the report's sections with one fake section (Lua source for its tools list: mixed tables can't cross
-- RPC), so the report doesn't depend on what's installed.
local function use_tools(tools)
  child.lua(
    ('require("config.health").sections = function() return { { name = "Fake", tools = %s } } end'):format(tools)
  )
end

-- The formulas of every `brew install` line in the README with (true) or without (false) --cask, sorted.
local function readme_formulas(cask)
  local formulas = {}
  for _, line in ipairs(vim.fn.readfile('README.md')) do
    local args = line:match('^brew install (.+)$')
    if args and (args:find('^%-%-cask ') ~= nil) == cask then
      vim.list_extend(formulas, vim.split(args:gsub('^%-%-cask ', ''), ' ', { trimempty = true }))
    end
  end
  table.sort(formulas)
  return formulas
end

local function table_formulas(cask)
  local formulas = child.lua(
    [[
    local cask, set = ...
    for _, section in ipairs(require('config.health').sections()) do
      for _, tool in ipairs(section.tools) do
        local formula = cask and tool.cask or not cask and tool.brew
        if formula then set[formula] = true end
      end
    end
    local list = vim.tbl_keys(set)
    table.sort(list)
    return list
  ]],
    { cask, {} }
  )
  return formulas
end

-- Every name the tool table lists under field (lsp or formatters).
local function listed(field)
  return child.lua(
    [[
    local field, set = ...
    for _, section in ipairs(require('config.health').sections()) do
      for _, tool in ipairs(section.tools) do
        for _, name in ipairs(tool[field] or {}) do set[name] = true end
      end
    end
    local list = vim.tbl_keys(set)
    table.sort(list)
    return list
  ]],
    { field, {} }
  )
end

describe('health', function()
  it('runs :checkhealth config without Lua errors', function()
    local lines = checkhealth()
    expect.equality(has_line(lines, 'Failed to run healthcheck'), false)
    expect.equality(has_line(lines, '^config:'), true)
    expect.equality(has_line(lines, '^Treesitter'), true)
    expect.equality(child.v.errmsg, '')
  end)

  it('reports found, missing, optional, broken and project tools', function()
    local dir = fake_node_scripts()
    use_tools([[{
      { 'nvim', version = true },
      { 'no-such-tool-xyz', brew = 'no-such-formula' },
      { 'no-such-optional-xyz', brew = 'optional-formula', optional = true },
      { 'false', version = true },
      { 'some-project-tool', project = true },
      { 'fake-node-ok' },
      { 'fake-node-broken' },
      { 'fake-node-env' },
      { 'fake-hang', version = true },
    }]])
    -- Short enough that fake-hang (sleep 5) times out, long enough that the real probes don't under load.
    child.lua('require("config.health").timeout = 2000')
    local lines = checkhealth()
    expect.equality(has_line(lines, '^Fake'), true)
    expect.equality(has_line(lines, 'OK %`nvim%` %d+%.%d+'), true)
    expect.equality(has_line(lines, 'WARNING %`no%-such%-tool%-xyz%` not found'), true)
    expect.equality(has_line(lines, 'brew install no%-such%-formula'), true)
    expect.equality(
      has_line(lines, '^%- %`no%-such%-optional%-xyz%` not found %(optional%) %(%`brew install optional%-formula%`%)'),
      true
    )
    expect.equality(has_line(lines, 'ERROR %`false%` is installed but %`false %-%-version%` failed'), true)
    expect.equality(has_line(lines, '^%- %`some%-project%-tool%`: project tool'), true)
    expect.equality(has_line(lines, 'OK %`fake%-node%-ok%` found %(Node 1%.2%.3%)'), true)
    expect.equality(has_line(lines, 'OK %`fake%-node%-env%` found %(Node 1%.2%.3%)'), true)
    local broken = ("ERROR %%`fake%%-node%%-broken%%` is installed but its Node, %%`%s%%`, doesn't run: Library not loaded"):format(
      vim.pesc(dir .. '/bad/node')
    )
    expect.equality(has_line(lines, broken), true)
    expect.equality(
      has_line(lines, 'ERROR %`fake%-hang%` is installed but %`fake%-hang %-%-version%` failed: timed out'),
      true
    )
  end)

  it('gives all the probes one timeout together, not one each', function()
    fake_node_scripts()
    use_tools([[{
      { 'fake-hang', version = true },
      { 'fake-hang', version = true },
      { 'fake-hang', version = true },
      { 'fake-hang', version = true },
    }]])
    child.lua('require("config.health").timeout = 400')
    local start = vim.uv.hrtime()
    checkhealth()
    local ms = (vim.uv.hrtime() - start) / 1e6
    -- One timeout each would be at least 1600 ms.
    expect.equality(ms < 1200, true)
  end)

  it("builds a Feature's section from its Declaration", function()
    child.lua([[require('plugins.lang.python').tools = { { 'no-such-python-tool-xyz', brew = 'no-such-formula' } }]])
    local lines = checkhealth()
    local heading = vim.iter(ipairs(lines)):find(function(_, line) return line:find('^Python') ~= nil end)
    expect.equality(heading ~= nil, true)
    local section = table.concat(vim.list_slice(lines, heading, heading + 6), '\n')
    expect.equality(section:find('no%-such%-python%-tool%-xyz') ~= nil, true)
    expect.equality(section:find('%`ruff%`') == nil, true)
  end)

  it('builds the Core, Treesitter, Git, formatting and AI sections from their Declarations', function()
    local sections = child.lua([[
      local sections = {}
      for _, section in ipairs(require('config.health').sections()) do
        sections[section.name] = section.tools
      end
      local ret = {}
      for _, module in ipairs({ 'plugins.snacks_core', 'plugins.treesitter', 'plugins.git', 'plugins.formatting', 'plugins.sidekick' }) do
        local feature = require(module)
        table.insert(ret, {
          module,
          feature.name,
          sections[feature.name] == feature.tools,
          vim.tbl_map(function(tool) return { tool[1], tool.optional == true, tool.project == true } end, feature.tools),
        })
      end
      return ret
    ]])
    expect.equality(sections, {
      {
        'plugins.snacks_core',
        'Core',
        true,
        { { 'git', false, false }, { 'rg', false, false }, { 'fd', false, false } },
      },
      { 'plugins.treesitter', 'Treesitter', true, { { 'tree-sitter', false, false }, { 'cc', false, false } } },
      { 'plugins.git', 'Git', true, { { 'lazygit', false, false }, { 'gh', false, false } } },
      -- The oxfmt rule's tools: oxfmt, and the project's own Prettier.
      {
        'plugins.formatting',
        'Formatting (the oxfmt rule)',
        true,
        { { 'oxfmt', false, false }, { 'prettier', false, true } },
      },
      { 'plugins.sidekick', 'AI (sidekick)', true, { { 'claude', true, false }, { 'opencode', true, false } } },
    })
  end)

  it('lists each tool once', function()
    local exes = child.lua([[
      local exes = {}
      for _, section in ipairs(require('config.health').sections()) do
        for _, tool in ipairs(section.tools) do table.insert(exes, tool[1]) end
      end
      return exes
    ]])
    local counts = {}
    for _, exe in ipairs(exes) do
      counts[exe] = (counts[exe] or 0) + 1
    end
    expect.equality(vim.tbl_filter(function(exe) return counts[exe] > 1 end, vim.tbl_keys(counts)), {})
  end)

  it('lists every server a Feature declares under one of its own tools', function()
    -- Each Feature on its own: { Feature, server } for every declared server none of its tools lists.
    local unlisted = child.lua([[
      local unlisted, checked = {}, 0
      for _, entry in ipairs(require('config.features').list()) do
        local feature, listed = entry.feature, {}
        for _, tool in ipairs(feature.tools or {}) do
          for _, name in ipairs(tool.lsp or {}) do listed[name] = true end
        end
        for name in pairs(feature.servers or {}) do
          checked = checked + 1
          if not listed[name] then table.insert(unlisted, { entry.module, name }) end
        end
      end
      return { checked > 0, unlisted }
    ]])
    expect.equality(unlisted, { true, {} })
  end)

  it('lists every formatter conform runs', function()
    local used = child.lua([[
      local formatting, set = require('plugins.formatting'), {}
      for _, formatters in pairs(formatting.registered()) do
        if formatters == 'oxfmt_rule' then formatters = formatting.oxfmt_rule_formatters() end
        for _, name in ipairs(formatters) do set[name] = true end
      end
      local list = vim.tbl_keys(set)
      table.sort(list)
      return list
    ]])
    expect.equality(listed('formatters'), used)
  end)

  it('matches the README brew lines', function()
    expect.equality(readme_formulas(false), table_formulas(false))
    expect.equality(readme_formulas(true), table_formulas(true))
  end)
end)
