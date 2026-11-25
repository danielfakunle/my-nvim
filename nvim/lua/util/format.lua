-- The autoformat switches, as in LazyVim: vim.b.autoformat when set, else vim.g.autoformat, on unless false.
local M = {}

---@param buf? integer Defaults to the current buffer.
---@return boolean
function M.enabled(buf)
  buf = (buf == nil or buf == 0) and vim.api.nvim_get_current_buf() or buf
  local baf = vim.b[buf].autoformat
  if baf ~= nil then return baf end
  return vim.g.autoformat ~= false
end

-- Switch autoformat globally (which drops the current buffer's override), or for the current buffer only.
---@param enable boolean
---@param buffer_only? boolean
function M.enable(enable, buffer_only)
  if buffer_only then
    vim.b.autoformat = enable
  else
    vim.g.autoformat = enable
    vim.b.autoformat = nil
  end
end

return M
