--- Buffer-local `gx` for markdown: open `(url)` when the cursor is on `[label](url)`.
local M = {}

local INLINE_LINK = '%[([^%]]*)%]%(([^%)]+)%)'

local function normalize_dest(dest)
  dest = vim.trim(dest)
  if dest:match('^<.->$') then
    dest = dest:sub(2, -2)
  end
  return dest
end

--- Destination to open when `col` (1-based) is on the link label `[...]`.
---@param line string
---@param col integer
---@return string?
function M.dest_from_link_label(line, col)
  local start = 1
  while true do
    local s, e, text, raw_dest = line:find(INLINE_LINK, start)
    if not s then
      return
    end
    local label_end = s + #text + 1
    if col >= s and col <= label_end then
      local dest = normalize_dest(raw_dest)
      if dest ~= '' then
        return dest
      end
      return
    end
    start = e + 1
  end
end

local function do_open(uri)
  if uri == '' or uri == nil then
    return
  end
  local cmd, err = vim.ui.open(uri)
  local rv = cmd and cmd:wait(1000) or nil
  if cmd and rv and rv.code ~= 0 then
    err = ('vim.ui.open: command %s (%d): %s'):format(
      (rv.code == 124 and 'timeout' or 'failed'),
      rv.code,
      vim.inspect(cmd.cmd)
    )
  end
  if err then
    vim.notify(err, vim.log.levels.ERROR)
  end
end

function M.open()
  local row, col = unpack(vim.api.nvim_win_get_cursor(0))
  local line = vim.api.nvim_buf_get_lines(0, row - 1, row, false)[1] or ''
  local dest = M.dest_from_link_label(line, col)
  if dest then
    do_open(dest)
    return
  end

  local ok, urls = pcall(require('vim.ui')._get_urls)
  if not ok or not urls then
    urls = {
      vim._with({ go = { isfname = vim.o.isfname .. ',@-@' } }, function()
        return vim.fn.expand('<cfile>')
      end),
    }
  end
  for _, url in ipairs(urls) do
    do_open(url)
  end
end

return M
