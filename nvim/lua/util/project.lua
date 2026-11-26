-- Project detection: facts about a buffer's (or directory's) project, read from its files. Not util.root, which is
-- the LSP → git → cwd answer pickers and terminals use.
--
-- Every upward search names its stopping point. Only package.json and node_modules reads are remembered (see
-- remember()), until a package.json is written or Neovim regains focus (back from an install in another terminal).
-- Config-file lookups are never cached.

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

-- A JSON file's top-level object, or nil when it's missing, unreadable, not JSON or not an object.
---@param file string
---@return table?
function M.read_json(file)
  local fd = io.open(file, 'r')
  if not fd then return nil end
  local text = fd:read('*a')
  fd:close()
  local ok, data = pcall(vim.json.decode, text)
  return ok and type(data) == 'table' and data or nil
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

---@param dir string
---@param stop string
---@return integer?
local function installed_major(dir, stop)
  for parent in upward(dir, stop) do
    local pkg = M.read_json(parent .. '/node_modules/typescript/package.json')
    local version = pkg and type(pkg.version) == 'string' and vim.version.parse(pkg.version)
    if version then return version.major end
  end
end

---@param dir string
---@param stop string
---@return integer?
local function declared_major(dir, stop)
  for parent in upward(dir, stop) do
    local pkg = M.read_json(parent .. '/package.json')
    if pkg then
      for _, field in ipairs({ 'devDependencies', 'dependencies', 'peerDependencies' }) do
        local deps = pkg[field]
        local spec = type(deps) == 'table' and deps.typescript
        if spec then return range_major(spec) end
      end
    end
  end
end

-- The project's TypeScript major version: the nearest installed node_modules/typescript, else the lower bound of
-- the nearest package.json typescript range, searching up to /. Remembered per directory.
---@param source? integer|string A buffer (0 or nil: the current one) or a directory.
---@return integer? major nil when unknown.
function M.typescript_major(source)
  local dir = dir_of(source)
  if not dir then return nil end
  return remember('typescript_major', dir, function() return installed_major(dir, '/') or declared_major(dir, '/') end)
end

-- Whether the project is on a TypeScript older than 7 (unknown counts as new).
---@param source? integer|string
---@return boolean
function M.typescript_legacy(source)
  local major = M.typescript_major(source)
  return major ~= nil and major < 7
end

return M
