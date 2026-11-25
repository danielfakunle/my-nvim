-- The project root of a buffer: the deepest LSP root (or workspace folder) containing the file, else the
-- nearest directory above it with a .git, else the cwd. Pickers and terminals use it for their "root" variants.
-- Call the module: require('util.root')(buf?).

local M = {}

---@param path string?
---@return string?
local function realpath(path)
  if not path or path == '' then return nil end
  local real = vim.uv.fs_realpath(path)
  return real and vim.fs.normalize(real) or nil
end

-- The real path of a buffer's file. For a file not on disk yet, the real path of the nearest existing directory
-- above it, with the rest of the path appended. Nil for no name or a URL (term://, oil://).
---@param name string
---@return string?
local function bufrealpath(name)
  if name == '' or name:match('^%w%w+://') then return nil end
  local path = vim.fs.normalize(vim.fs.abspath(name))
  local rest = {} ---@type string[]
  while true do
    local real = realpath(path)
    if real then return #rest == 0 and real or vim.fs.normalize(real .. '/' .. table.concat(rest, '/')) end
    local parent = vim.fs.dirname(path)
    if parent == path then return nil end
    table.insert(rest, 1, vim.fs.basename(path))
    path = parent
  end
end

---@param dir string
---@param bufpath string
local function contains(dir, bufpath) return bufpath == dir or vim.startswith(bufpath, dir .. '/') end

---@param buf integer
---@param bufpath string?
---@return string?
local function lsp_root(buf, bufpath)
  if not bufpath then return nil end
  local best ---@type string?
  for _, client in ipairs(vim.lsp.get_clients({ bufnr = buf })) do
    local dirs = { client.root_dir }
    for _, folder in ipairs(client.workspace_folders or {}) do
      dirs[#dirs + 1] = vim.uri_to_fname(folder.uri)
    end
    for _, path in ipairs(dirs) do
      local dir = realpath(path)
      if dir and contains(dir, bufpath) and (not best or #dir > #best) then best = dir end
    end
  end
  return best
end

---@param path string
---@return string?
local function git_root(path) return realpath(vim.fs.root(path, '.git')) end

---@param buf? integer Buffer number, default the current buffer.
---@return string
function M.get(buf)
  local bufnr = (buf == nil or buf == 0) and vim.api.nvim_get_current_buf() or buf --[[@as integer]]
  local bufpath = bufrealpath(vim.api.nvim_buf_get_name(bufnr))
  local cwd = realpath(vim.uv.cwd()) or assert(vim.uv.cwd())
  return lsp_root(bufnr, bufpath) or git_root(bufpath or cwd) or cwd
end

-- The repo containing root(), for tools that want the whole repo (lazygit, git log); root() outside a repo.
---@param buf? integer
---@return string
function M.git(buf)
  local root = M.get(buf)
  return git_root(root) or root
end

return setmetatable(M, {
  __call = function(_, buf) return M.get(buf) end,
})
