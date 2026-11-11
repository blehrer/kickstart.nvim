--- Buffer-local `gx` for markdown: open HTTP links; follow relative file links in-editor.
local M = {}

local function normalize_dest(dest)
  dest = vim.trim(dest)
  dest = dest:gsub('^<%s*(.-)%s*>$', '%1')
  return dest
end

---@param line string
---@param start_col integer 1-based index of first char inside `(`
---@return string? dest, integer? close_paren 1-based index of closing `)`
local function parse_paren_dest(line, start_col)
  local open = line:sub(start_col, start_col)
  if open == '<' then
    local close_angle = line:find('>', start_col + 1, true)
    if not close_angle then
      return
    end
    if line:sub(close_angle + 1, close_angle + 1) ~= ')' then
      return
    end
    return line:sub(start_col + 1, close_angle - 1), close_angle + 1
  end
  local close_paren = line:find(')', start_col, true)
  if not close_paren then
    return
  end
  return line:sub(start_col, close_paren - 1), close_paren
end

---@param line string
---@param col integer 1-based
---@return boolean
local function cursor_in_inline_code(line, col)
  local i = 1
  while true do
    local s, e = line:find('`[^`]*`', i)
    if not s then
      return false
    end
    if col >= s and col <= e then
      return true
    end
    i = e + 1
  end
end

---@param bufnr integer
---@param row integer 1-based
---@param col integer 1-based
local function cursor_in_code_context(bufnr, row, col)
  local line = vim.api.nvim_buf_get_lines(bufnr, row - 1, row, false)[1] or ''
  if cursor_in_inline_code(line, col) then
    return true
  end
  if vim.treesitter.highlighter.active[bufnr] then
    local ok, node = pcall(vim.treesitter.get_node, { row - 1, col - 1, true }, bufnr)
    if ok and node then
      while node do
        local t = node:type()
        if t == 'fenced_code_block' or t == 'indented_code_block' or t == 'code' then
          return true
        end
        node = node:parent()
      end
    end
    return false
  end
  -- ponytail: line scan when TS off; only exact fence lines, not “stuck open” forever
  return (line:match('^```') ~= nil)
end

--- Destination when `col` (1-based) is anywhere in `[label](dest)`.
---@param line string
---@param col integer
---@return string?
function M.dest_from_inline_link(line, col)
  local search = 1
  while true do
    local label_start, label_end, _ = line:find('%[([^%]]*)%]', search)
    if not label_start then
      return
    end
    if line:sub(label_end + 1, label_end + 1) ~= '(' then
      search = label_end + 1
    else
      local raw_dest, close_paren = parse_paren_dest(line, label_end + 2)
      if raw_dest and close_paren and col >= label_start and col <= close_paren then
        local dest = normalize_dest(raw_dest)
        if dest ~= '' then
          return dest
        end
        return
      end
      search = close_paren and (close_paren + 1) or (label_end + 2)
    end
  end
end

---@deprecated use dest_from_inline_link
M.dest_from_link_label = M.dest_from_inline_link

---@param dest string
---@param bufnr integer
---@return string path, string? fragment
function M.resolve_local_dest(dest, bufnr)
  dest = normalize_dest(dest)
  local path, frag = dest:match('^([^#]*)#?(.*)$')
  path = path or dest
  frag = (frag ~= nil and frag ~= '') and frag or nil
  if path:match('^https?://') or path:match('^mailto:') then
    return dest, nil
  end
  if path:match('^%w+:') then
    return path, frag
  end
  local name = vim.api.nvim_buf_get_name(bufnr)
  if name == '' then
    return path, frag
  end
  local base = vim.fs.dirname(vim.fs.normalize(name))
  path = vim.fs.normalize(base .. '/' .. path)
  return path, frag
end

local function jump_to_fragment(path, fragment)
  fragment = fragment:gsub('\\ ', ' ')
  fragment = vim.uri_decode(fragment)
  local resolve = require('markdown_xanadu.resolve')
  local line, col = resolve.resolve_anchor(path, fragment, nil)
  vim.api.nvim_win_set_cursor(0, { line, col })
  vim.cmd('normal! zt')
end

local function follow_local(path, fragment)
  if vim.uv.fs_stat(path) == nil then
    vim.notify('markdown gx: file not found: ' .. path, vim.log.levels.ERROR)
    return
  end
  vim.cmd('edit ' .. vim.fn.fnameescape(path))
  if fragment then
    jump_to_fragment(path, fragment)
  end
end

local function follow_xanadu_link(bufnr)
  local parse = require('markdown_xanadu.parse')
  local resolve = require('markdown_xanadu.resolve')
  local row, col = unpack(vim.api.nvim_win_get_cursor(0))
  local link = parse.link_at_cursor(bufnr, row - 1, col - 1)
  if not link then
    return false
  end
  local r = resolve.resolve(bufnr, link)
  if not r or not r.exists then
    return false
  end
  vim.cmd('edit ' .. vim.fn.fnameescape(r.file))
  vim.api.nvim_win_set_cursor(0, { r.line, r.col })
  vim.cmd('normal! zt')
  return true
end

local function do_open(uri)
  if uri == '' or uri == nil then
    return
  end
  local cmd, err = vim.ui.open(uri)
  if not cmd then
    if err then
      vim.notify(err, vim.log.levels.ERROR)
    end
    return
  end
  local rv = cmd:wait(1000)
  if rv and rv.code ~= 0 and rv.code ~= 124 then
    vim.notify(
      ('vim.ui.open failed (%d): %s'):format(rv.code, vim.inspect(cmd.cmd)),
      vim.log.levels.ERROR
    )
  end
end

function M.bind_buffer(bufnr)
  bufnr = bufnr or vim.api.nvim_get_current_buf()
  vim.keymap.set(
    'n',
    'gx',
    function()
      M.open()
    end,
    { buffer = bufnr, noremap = true, silent = true, desc = 'Open link under cursor (markdown)' }
  )
end

function M.open()
  local bufnr = vim.api.nvim_get_current_buf()
  local row, col = unpack(vim.api.nvim_win_get_cursor(0))
  local line = vim.api.nvim_buf_get_lines(bufnr, row - 1, row, false)[1] or ''
  local dest = M.dest_from_inline_link(line, col)
  if not dest and line:sub(col, col + 1) == '![' then
    dest = M.dest_from_inline_link(line, col + 2)
  end

  if not dest then
    local parse = require('markdown_xanadu.parse')
    local link = parse.link_at_cursor(bufnr, row - 1, col - 1)
    if link then
      dest = link.path
      if link.heading then
        dest = dest .. '#' .. link.heading
      end
    end
  end

  -- Backticks inside `[label](url)` are inline code spans; still follow the link.
  if not dest and cursor_in_code_context(bufnr, row, col) then
    return
  end

  if dest then
    if dest:match('^https?://') or dest:match('^mailto:') then
      do_open(dest)
      return
    end
    local path, frag = M.resolve_local_dest(dest, bufnr)
    follow_local(path, frag)
    return
  end

  if follow_xanadu_link(bufnr) then
    return
  end

  -- ponytail: skip vim.ui._get_urls on markdown (TS assert / wrong <cfile>); stock gx is not a safe fallback
  vim.notify('markdown gx: no link at cursor', vim.log.levels.INFO)
end

return M
