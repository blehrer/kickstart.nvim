--- Map buffer names to paths git and pickers understand.
---
--- Snacks git pickers call `nvim_buf_get_name` and pass the result to `git`.
--- Oil directory buffers are named `oil:///abs/path/` — valid for Neovim, invalid for git.
--- Normal buffers and plain paths pass through unchanged; other `scheme://` buffers return nil.
local M = {}

--- Parse a bare `oil://` URL when no Oil buffer is loaded (e.g. string passed to `get_root`).
---@param path string
---@return string?
local function oil_url_to_path(path)
  local ok, util = pcall(require, 'oil.util')
  if not ok then
    return nil
  end
  local scheme, posix = util.parse_url(path)
  if scheme ~= 'oil://' or not posix then
    return nil
  end
  local fs = require('oil.fs')
  return vim.fs.normalize(fs.posix_to_os_path(posix))
end

---@param buf_or_path? number|string buffer number or path string
---@return string?
function M.resolve(buf_or_path)
  local path ---@type string?
  local buf ---@type number?

  if buf_or_path == nil then
    buf = 0
    path = vim.api.nvim_buf_get_name(buf)
  elseif type(buf_or_path) == 'number' then
    buf = buf_or_path == 0 and vim.api.nvim_get_current_buf() or buf_or_path
    path = vim.api.nvim_buf_get_name(buf)
  else
    path = buf_or_path
  end

  if not path or path == '' then
    return nil
  end

  if path:match('^oil://') then
    -- Prefer Oil's live buffer state over parsing the URL (trailing slash, adapter paths).
    if buf and vim.api.nvim_buf_is_valid(buf) then
      local ok, dir = pcall(function()
        return require('oil').get_current_dir(buf)
      end)
      if ok and dir then
        return vim.fs.normalize(dir)
      end
    end
    return oil_url_to_path(path)
  end

  if path:match('^%a[%w+.-]*://') then
    return nil
  end

  return vim.fs.normalize(path)
end

--- Directory listing under the cursor — used for `git_log_file` / `git_log_line` from Oil.
---@param buf number
---@param win number
---@return { path: string, type: 'file'|'directory' }?
function M.oil_cursor_path(buf, win)
  local ok, oil = pcall(require, 'oil')
  if not ok then
    return nil
  end
  if not vim.api.nvim_buf_is_valid(buf) then
    return nil
  end

  local dir = oil.get_current_dir(buf)
  if not dir then
    return nil
  end
  dir = vim.fs.normalize(dir)

  local lnum = vim.api.nvim_win_get_cursor(win)[1]
  local entry = oil.get_entry_on_line(buf, lnum)
  if not entry or entry.name == '..' or entry.id == 0 then
    return { path = dir, type = 'directory' }
  end

  local name = entry.parsed_name or entry.name
  local full = vim.fs.normalize(vim.fs.joinpath(dir, name))
  if entry.type == 'directory' then
    if not vim.endswith(full, '/') then
      full = full .. '/'
    end
    return { path = full, type = 'directory' }
  end
  return { path = full, type = 'file' }
end

--- Overrides for Snacks `snacks.picker.source.git.log` when `current_file` or `current_line` is set.
--- Returns nil when the stock path logic is fine; false + message when Oil cannot satisfy the picker.
---@param buf number
---@param win number
---@param opts snacks.picker.git.log.Config
---@return table? override `{ path, line?, file_only? }`
---@return string? err when returning nil/false first value
function M.git_log_override(buf, win, opts)
  if not opts.current_line and not opts.current_file then
    return nil
  end

  local name = vim.api.nvim_buf_get_name(buf)
  if name == '' or not name:match('^oil://') then
    if name:match('^%a[%w+.-]*://') then
      return false, 'Git pickers need a normal file path'
    end
    return nil
  end

  local target = M.oil_cursor_path(buf, win)
  if not target then
    return false, 'Could not resolve Oil path'
  end

  if target.type == 'directory' then
    if opts.current_line then
      return false, 'Git log line needs a file — put the cursor on a file in Oil'
    end
    return { path = target.path }
  end

  -- Oil rows are not file buffers: no real line number. `file_only` maps git_log_line → whole-file log.
  if opts.current_line then
    return { path = target.path, file_only = true }
  end
  return { path = target.path }
end

return M