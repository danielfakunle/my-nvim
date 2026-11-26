-- Project detection: facts about a buffer's (or directory's) project, read from its files. Not util.root, which is
-- the LSP → git → cwd answer pickers and terminals use.
--
-- Every upward search names its stopping point: the oxlint root prefers the git repo's top-level config, the
-- monorepo search stops at the git root, and the Tailwind, formatter-config, project-tool and TypeScript searches walk
-- up to /.
-- Only package.json and node_modules reads are remembered (see remember()), until a package.json is written or Neovim
-- regains focus (back from an install in another terminal). Config-file lookups are never cached.

local M = {}

-- The remembered package.json / node_modules answers, by kind, then by key (a directory or file).
---@type table<string, table<string, unknown>>
local cache = {}

local watching = false

-- Created on first use, so requiring the module has no side effects.
local function watch()
  if watching then return end
  watching = true
  vim.api.nvim_create_autocmd({ 'FocusGained', 'BufWritePost' }, {
    group = vim.api.nvim_create_augroup('config_project', { clear = true }),
    desc = 'Forget the package.json and node_modules reads so far',
    callback = function(ev)
      if ev.event == 'FocusGained' or vim.fs.basename(ev.match) == 'package.json' then cache = {} end
    end,
  })
end

-- The answer remembered for kind and key, computing it on the first ask. A nil answer is remembered too.
---@generic T
---@param kind string
---@param key string
---@param compute fun(): T
---@return T
local function remember(kind, key, compute)
  watch()
  cache[kind] = cache[kind] or {}
  local value = cache[kind][key]
  if value == nil then
    value = compute()
    if value == nil then value = false end
    cache[kind][key] = value
  end
  if value == false then return nil end
  return value
end

-- dir, then each directory above it, up to and including stop (or up to / if stop isn't above dir).
---@param dir string
---@param stop string
---@return fun(): string?
local function upward(dir, stop)
  local next_dir = dir ---@type string?
  return function()
    local current = next_dir
    if current then
      local parent = vim.fs.dirname(current)
      next_dir = (current ~= stop and parent ~= current) and parent or nil
    end
    return current
  end
end

-- The directory a source stands for: the directory itself, or a buffer's file's directory (0 or nil: the current
-- buffer). Nil for a buffer with no file.
---@param source? integer|string
---@return string?
local function dir_of(source)
  if type(source) == 'string' then return vim.fs.normalize(vim.fs.abspath(source)) end
  local buf = (source == nil or source == 0) and vim.api.nvim_get_current_buf() or source --[[@as integer]]
  local name = vim.api.nvim_buf_get_name(buf)
  if name == '' then return nil end
  return vim.fs.dirname(vim.fs.normalize(vim.fs.abspath(name)))
end

-- ask(dir) with the directory source stands for (see dir_of()), or nil for a buffer with no file.
---@generic T
---@param source? integer|string
---@param ask fun(dir: string): T?
---@return T?
local function in_dir(source, ask)
  local dir = dir_of(source)
  if dir then return ask(dir) end
end

-- A file's text, or nil when it's missing or unreadable.
---@param file string
---@return string?
local function read_file(file)
  local fd = io.open(file, 'r')
  if not fd then return nil end
  local text = fd:read('*a')
  fd:close()
  return text
end

-- A JSON file's top-level object, or nil when it's missing, unreadable, not JSON or not an object.
---@param file string
---@return table?
function M.read_json(file)
  local text = read_file(file)
  if not text then return nil end
  local ok, data = pcall(vim.json.decode, text)
  return ok and type(data) == 'table' and data or nil
end

-- The directory holding a config named in markers, searching from source's directory up to stop. markers work as
-- in vim.fs.root(): each entry is searched for in turn, so an earlier one found anywhere up to stop beats a nearer
-- later one; a nested list is a group of equal priority, where the nearest directory wins (then the first name in
-- it, as vim.fs.find() does). A name with a path in it (theme/static_src/tailwind.config.js) gives the directory the
-- file is in. Never cached.
---@param source? integer|string A buffer (0 or nil: the current one) or a directory.
---@param markers (string|string[])[]
---@param stop string
---@return string?
function M.nearest_config(source, markers, stop)
  return in_dir(source, function(dir)
    for _, marker in ipairs(markers) do
      local names = type(marker) == 'table' and marker or { marker }
      for parent in upward(dir, stop) do
        for _, name in ipairs(names) do
          local file = parent .. '/' .. name
          if vim.uv.fs_stat(file) then return vim.fs.dirname(file) end
        end
      end
    end
  end)
end

-- The repo source is in: the directory holding the nearest .git (a directory, or a worktree's file), up to /.
---@param source? integer|string
---@return string?
local function git_root(source) return M.nearest_config(source, { '.git' }, '/') end

local oxlint_configs = { '.oxlintrc.json', '.oxlintrc.jsonc', 'oxlint.config.ts' }

-- Where oxlint runs for source: the repo's top-level oxlint config, else the nearest one up to /, the names taking
-- precedence in their order (.oxlintrc.json anywhere above beats a nearer oxlint.config.ts). Nil without one.
---@param source? integer|string
---@return string?
function M.oxlint_root(source)
  local git = git_root(source)
  return git and M.nearest_config(git, oxlint_configs, git) or M.nearest_config(source, oxlint_configs, '/')
end

-- dir's package.json, read with read_json and remembered.
---@param dir string
---@return table?
local function package_json(dir)
  local file = dir .. '/package.json'
  return remember('package_json', file, function() return M.read_json(file) end)
end

local workspace_markers = { 'pnpm-workspace.yaml', 'turbo.json', 'nx.json' }

-- The nearest JS monorepo root above source, searching no higher than its git repo (up to / outside one): a workspace
-- marker, or a package.json with a top-level "workspaces" field. (A stray turbo.json in ~/Developer mustn't make
-- every repo below it a monorepo.)
---@param source? integer|string
---@return string?
function M.monorepo_root(source)
  return in_dir(source, function(dir)
    for parent in upward(dir, git_root(dir) or '/') do
      if M.nearest_config(parent, workspace_markers, parent) then return parent end
      local pkg = package_json(parent)
      if pkg and type(pkg.workspaces) == 'table' then return parent end
    end
  end)
end

-- Tailwind's config files: lspconfig's tailwindcss root markers, without its .git fallback.
-- stylua: ignore
local tailwind_configs = {
  'tailwind.config.js', 'tailwind.config.cjs', 'tailwind.config.mjs', 'tailwind.config.ts',
  'postcss.config.js', 'postcss.config.cjs', 'postcss.config.mjs', 'postcss.config.ts',
  'theme/static_src/tailwind.config.js', 'theme/static_src/tailwind.config.cjs',
  'theme/static_src/tailwind.config.mjs', 'theme/static_src/tailwind.config.ts',
  'theme/static_src/postcss.config.js',
}

-- The nearest file named one of names (a directory's names in their order), from dir up to /.
---@param dir string
---@param names string[]
---@return string?
local function nearest_file(dir, names)
  for parent in upward(dir, '/') do
    for _, name in ipairs(names) do
      local file = parent .. '/' .. name
      local stat = vim.uv.fs_stat(file)
      if stat and stat.type == 'file' then return file end
    end
  end
end

-- Whether a decoded JSON value has word in a key or a string, at any depth.
---@param value unknown
---@param word string
---@return boolean
local function json_mentions(value, word)
  if type(value) == 'string' then return value:find(word, 1, true) ~= nil end
  if type(value) ~= 'table' then return false end
  for key, item in pairs(value) do
    if json_mentions(key, word) or json_mentions(item, word) then return true end
  end
  return false
end

-- Whether file has word anywhere, as lspconfig's root_markers_with_field() checks: a package.json read as JSON (and
-- remembered), any other file as text (never cached).
---@param file string
---@param word string
---@return boolean
local function mentions(file, word)
  if vim.fs.basename(file) == 'package.json' then return json_mentions(package_json(vim.fs.dirname(file)), word) end
  local text = read_file(file)
  return text ~= nil and text:find(word, 1, true) ~= nil
end

-- The root of the Tailwind project source is in (lspconfig's tailwindcss markers), searching up to /: the nearest
-- directory with a Tailwind or PostCSS config, or the nearest package.json (or package.json5) if it mentions
-- tailwindcss, or the nearest mix.lock or Gemfile.lock if it mentions tailwind. A config under theme/static_src gives
-- that directory. Nil without one (Tailwind v4 needs no config file).
---@param source? integer|string
---@return string?
function M.tailwind_root(source)
  return in_dir(source, function(dir)
    local markers = vim.list_extend({}, tailwind_configs)
    for _, found in ipairs({
      { nearest_file(dir, { 'package.json', 'package.json5' }), 'tailwindcss' },
      { nearest_file(dir, { 'mix.lock', 'Gemfile.lock' }), 'tailwind' },
    }) do
      local file, word = found[1], found[2]
      if file and mentions(file, word) then table.insert(markers, vim.fs.basename(file)) end
    end
    return M.nearest_config(dir, { markers }, '/')
  end)
end

local oxfmt_configs = { '.oxfmtrc.json', '.oxfmtrc.jsonc', 'oxfmt.config.ts', 'oxfmt.config.mts' }

-- Prettier's config files: the list conform's prettier formatter finds its cwd with (prettierd.lua's
-- config_file_names), plus package.json's "prettier" key, checked separately.
-- stylua: ignore
local prettier_configs = {
  '.prettierrc', '.prettierrc.json', '.prettierrc.yml', '.prettierrc.yaml', '.prettierrc.json5', '.prettierrc.js',
  '.prettierrc.cjs', '.prettierrc.mjs', '.prettierrc.ts', '.prettierrc.cts', '.prettierrc.mts', '.prettierrc.toml',
  'prettier.config.js', 'prettier.config.cjs', 'prettier.config.mjs', 'prettier.config.ts', 'prettier.config.cts',
  'prettier.config.mts',
}

-- The directory holding the nearest Prettier config, whatever its name, up to / (conform's prettier cwd: any directory
-- entry with a config's name, or a package.json with a "prettier" key). Not nearest_config(): conform counts a
-- dangling symlink with a config's name (hence lstat), which fs_stat() would skip.
---@param dir string
---@return string?
local function prettier_root(dir)
  for parent in upward(dir, '/') do
    for _, name in ipairs(prettier_configs) do
      if vim.uv.fs_lstat(parent .. '/' .. name) then return parent end
    end
    local pkg = package_json(parent)
    if pkg and pkg.prettier then return parent end
  end
end

-- The nearer formatter config (the oxfmt rule's question): 'oxfmt' or 'prettier', and the directory holding it,
-- searching up to /. Nil when there's neither. The Prettier config is the nearest one; the oxfmt config's names take
-- precedence in their order, as in nearest_config(). oxfmt wins a tie (both in one directory).
---@param source? integer|string
---@return 'oxfmt'|'prettier'|nil kind
---@return string? dir
function M.formatter_config(source)
  local found = in_dir(source, function(dir)
    local prettier, oxfmt = prettier_root(dir), M.nearest_config(dir, oxfmt_configs, '/')
    -- Both are dir or above it, so the longer path is the nearer one.
    if prettier and not (oxfmt and #oxfmt >= #prettier) then return { 'prettier', prettier } end
    if oxfmt then return { 'oxfmt', oxfmt } end
  end)
  if found then return found[1], found[2] end
end

-- The path of a project tool installed in the nearest node_modules/.bin that has it, searching up to /. Nil when
-- it isn't installed. Remembered per directory.
---@param source? integer|string
---@param name string The executable, e.g. 'prettier'.
---@return string?
function M.project_tool(source, name)
  return in_dir(source, function(dir)
    return remember('project_tool:' .. name, dir, function()
      for parent in upward(dir, '/') do
        local bin = parent .. '/node_modules/.bin/' .. name
        if vim.fn.executable(bin) == 1 then return bin end
      end
      return nil
    end)
  end)
end

-- The lower-bound major of a typescript dependency range, or nil when it has none ('latest', '*', 'workspace:*').
---@param spec unknown
---@return integer?
local function range_major(spec)
  if type(spec) ~= 'string' then return nil end
  spec = vim.trim(spec):gsub('^npm:typescript@', '')
  if spec == '' or spec:find('[:/]') or spec:find('^[*xX]$') then return nil end
  local ok, range = pcall(vim.version.range, spec)
  return ok and range and range.from.major or nil
end

-- The first answer read gives, asked of dir and then each directory above it, up to /. read returns nil to look
-- further up, or false to stop there with no answer (nil).
---@param dir string
---@param read fun(parent: string): integer|false|nil
---@return integer?
local function first_upward(dir, read)
  for parent in upward(dir, '/') do
    local answer = read(parent)
    if answer ~= nil then return answer or nil end
  end
end

-- The major of the nearest installed node_modules/typescript.
---@param dir string
---@return integer?
local function installed_major(dir)
  return first_upward(dir, function(parent)
    local pkg = M.read_json(parent .. '/node_modules/typescript/package.json')
    local version = pkg and type(pkg.version) == 'string' and vim.version.parse(pkg.version)
    if version then return version.major end
  end)
end

-- The lower bound of the nearest package.json typescript range: the nearest package.json declaring typescript
-- answers, even with a range that has no lower bound.
---@param dir string
---@return integer?
local function declared_major(dir)
  return first_upward(dir, function(parent)
    local pkg = M.read_json(parent .. '/package.json') or {}
    for _, field in ipairs({ 'devDependencies', 'dependencies', 'peerDependencies' }) do
      local deps = pkg[field]
      local spec = type(deps) == 'table' and deps.typescript
      if spec then return range_major(spec) or false end
    end
  end)
end

-- The project's TypeScript major version: the nearest installed node_modules/typescript, else the lower bound of
-- the nearest package.json typescript range, searching up to /. Remembered per directory.
---@param source? integer|string A buffer (0 or nil: the current one) or a directory.
---@return integer? major nil when unknown.
function M.typescript_major(source)
  return in_dir(source, function(dir)
    return remember('typescript_major', dir, function() return installed_major(dir) or declared_major(dir) end)
  end)
end

-- Whether the project is on a TypeScript older than 7 (unknown counts as new).
---@param source? integer|string
---@return boolean
function M.typescript_legacy(source)
  local major = M.typescript_major(source)
  return major ~= nil and major < 7
end

return M
