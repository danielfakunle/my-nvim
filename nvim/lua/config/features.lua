-- The Feature list: every Feature, in startup order, and the startup code that applies their Declarations (see
-- docs/adr/0003-features-declare-data.md). health.lua and the scripts read the same list.
--
-- A Feature module returns a Feature and does nothing when required:
--   name       its :checkhealth section heading (needed when it declares tools)
--   tools      its external tools (config.health.Tool, see health.lua)
--   servers    { [vim.lsp.config name] = config table ({} for lspconfig's defaults) }, configured and enabled
--   formatters { [filetype] = conform formatter names | 'oxfmt_rule' }, registered with the formatting module
--   parsers    treesitter parsers, all installed in one call
--   clues      { [keys] = label } mini.clue group labels for the prefixes it maps under (keys like '<Leader>g'),
--              which ui.lua turns into mini.clue's groups. A prefix several Features map under is declared once.
--   setup      the code that has to run (plugin setup() calls, keymaps, autocmds), after the rest is applied
-- Every field is optional.

local M = {}

-- LuaLS also sees this file through the deps/xdg/config/nvim symlink, so it counts every type here twice.
---@diagnostic disable-next-line: duplicate-doc-alias
---@alias config.Feature { name?: string, tools?: config.health.Tool[], servers?: table<string, vim.lsp.Config>, formatters?: table<string, string[] | 'oxfmt_rule'>, parsers?: string[], clues?: table<string, string>, setup?: fun() }

-- Order matters: snacks_core's Snacks.setup() before the modules using Snacks, completion (blink) before Lua's
-- blink source, formatting (conform's setup() rebuilds its table) before the Language features register
-- formatters, and comments (ts-comments replaces vim.filetype.get_option) before markdown, which wraps it.
M.modules = {
  'plugins.snacks_core',
  'plugins.editing',
  'plugins.treesitter',
  'plugins.textobjects',
  'plugins.ui',
  'plugins.git',
  'plugins.comments',
  'plugins.lsp',
  'plugins.completion',
  'plugins.formatting',
  'plugins.sidekick',
  'plugins.sessions',
  'plugins.starter',
  'plugins.lang.python',
  'plugins.lang.shell',
  'plugins.lang.typescript',
  'plugins.lang.json',
  'plugins.lang.yaml',
  'plugins.lang.toml',
  'plugins.lang.web',
  'plugins.lang.markdown',
  'plugins.lang.lua',
}

-- Every module in order, with its Feature. Requiring a Feature needs no plugin, so this works anywhere the config is
-- on the runtimepath.
---@return { module: string, feature: config.Feature }[]
function M.list()
  return vim.tbl_map(function(module) return { module = module, feature = require(module) } end, M.modules)
end

-- Every parser the Features declare, in order, each once.
---@return string[]
function M.parsers()
  local parsers, seen = {}, {} ---@type string[], table<string, true>
  for _, entry in ipairs(M.list()) do
    for _, lang in ipairs(entry.feature.parsers or {}) do
      if not seen[lang] then
        seen[lang], parsers[#parsers + 1] = true, lang
      end
    end
  end
  return parsers
end

-- Every clue group label the Features declare, by keys.
---@return table<string, string>
function M.clues()
  local clues = {} ---@type table<string, string>
  for _, entry in ipairs(M.list()) do
    for keys, label in pairs(entry.feature.clues or {}) do
      clues[keys] = label
    end
  end
  return clues
end

---@param feature config.Feature
local function apply(feature)
  local servers = vim.tbl_keys(feature.servers or {})
  table.sort(servers)
  for _, name in ipairs(servers) do
    vim.lsp.config(name, feature.servers[name])
  end
  if #servers > 0 then vim.lsp.enable(servers) end
  if feature.formatters then require('plugins.formatting').register(feature.formatters) end
  if feature.setup then feature.setup() end
end

-- Start every Feature, in order. Run after config.pack, so every plugin is on the runtimepath.
function M.setup()
  -- Async, and a no-op for parsers already installed, so it's safe on every startup.
  local parsers = M.parsers()
  if #parsers > 0 then require('nvim-treesitter').install(parsers) end

  for _, entry in ipairs(M.list()) do
    apply(entry.feature)
  end
end

return M
