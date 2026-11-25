-- The TypeScript major version a buffer's project uses, so the TS/JS language feature can pick its server: `tsc`
-- (TypeScript 7's native server) unless the project is on an older TypeScript, which gets vtsls instead.
--
-- Walks up from the buffer for an installed node_modules/typescript and reads its version. Failing that, takes the
-- lower bound of the nearest package.json typescript range. Otherwise unknown. Answers are remembered per directory
-- until a package.json is written or Neovim regains focus (back from an install in another terminal).

local M = {}

---@type table<string, integer|false>
local cache = {}

vim.api.nvim_create_autocmd({ 'FocusGained', 'BufWritePost' }, {
  group = vim.api.nvim_create_augroup('config_ts_version', { clear = true }),
  desc = 'Forget the TypeScript versions read so far',
  callback = function(ev)
    if ev.event == 'FocusGained' or vim.fs.basename(ev.match) == 'package.json' then cache = {} end
  end,
})

---@param file string
---@return table?
local function read_json(file)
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
---@return integer?
local function installed_major(dir)
  for parent in vim.fs.parents(dir .. '/_') do
    local pkg = read_json(parent .. '/node_modules/typescript/package.json')
    local version = pkg and type(pkg.version) == 'string' and vim.version.parse(pkg.version)
    if version then return version.major end
  end
end

---@param dir string
---@return integer?
local function declared_major(dir)
  for parent in vim.fs.parents(dir .. '/_') do
    local pkg = read_json(parent .. '/package.json')
    if pkg then
      for _, field in ipairs({ 'devDependencies', 'dependencies', 'peerDependencies' }) do
        local deps = pkg[field]
        local spec = type(deps) == 'table' and deps.typescript
        if spec then return range_major(spec) end
      end
    end
  end
end

---@param buf? integer Defaults to the current buffer.
---@return integer? major The project's TypeScript major version, nil when unknown.
function M.major(buf)
  buf = (buf == nil or buf == 0) and vim.api.nvim_get_current_buf() or buf --[[@as integer]]
  local name = vim.api.nvim_buf_get_name(buf)
  if name == '' then return nil end
  local dir = vim.fs.dirname(vim.fs.normalize(vim.fs.abspath(name)))
  if cache[dir] == nil then cache[dir] = installed_major(dir) or declared_major(dir) or false end
  return cache[dir] or nil
end

-- Whether the buffer's project is on a TypeScript older than 7 (unknown counts as new).
---@param buf? integer
---@return boolean
function M.legacy(buf)
  local major = M.major(buf)
  return major ~= nil and major < 7
end

return M
