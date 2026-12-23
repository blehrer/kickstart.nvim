local M = {}

local REF_DEF = '^%s*%[[^%]]+%]:'
local IGNORE_START = '<!-- prettier-ignore-start -->'
local IGNORE_END = '<!-- prettier-ignore-end -->'

local function is_table_line(line)
  return line:match('^%s*|') ~= nil
end

local function fence_opener(line)
  return line:match('^(%s*[`~]+)%s*')
end

local function is_fence_line(line)
  return fence_opener(line) ~= nil
end

local function fence_closes(line, marker)
  local tick = marker:match('[`~]+')
  if not tick then
    return false
  end
  local ch = tick:sub(1, 1)
  local close = line:match('^%s*([' .. ch .. ']+)%s*$')
  return close ~= nil and #close >= #tick
end

function M.should_skip(lines)
  for _, line in ipairs(lines) do
    if is_table_line(line) or is_fence_line(line) then
      return true
    end
  end
  return false
end

--- Block segmentation (tables, fences, prose). Useful for range checks and tests.
function M.segment_body(lines)
  local segments = {}
  local i = 1
  while i <= #lines do
    local line = lines[i]
    local opener = fence_opener(line)
    if opener then
      local chunk = { line }
      i = i + 1
      while i <= #lines and not fence_closes(lines[i], opener) do
        chunk[#chunk + 1] = lines[i]
        i = i + 1
      end
      if i <= #lines then
        chunk[#chunk + 1] = lines[i]
        i = i + 1
      end
      segments[#segments + 1] = { kind = 'raw', lines = chunk }
    elseif is_table_line(line) then
      local chunk = {}
      while i <= #lines and is_table_line(lines[i]) do
        chunk[#chunk + 1] = lines[i]
        i = i + 1
      end
      segments[#segments + 1] = { kind = 'raw', lines = chunk }
    else
      local chunk = {}
      while i <= #lines and not is_fence_line(lines[i]) and not is_table_line(lines[i]) do
        chunk[#chunk + 1] = lines[i]
        i = i + 1
      end
      if #chunk > 0 then
        segments[#segments + 1] = { kind = 'prose', lines = chunk }
      end
    end
  end
  return segments
end

local function wrap_raw_blocks(lines)
  local out = {}
  for _, seg in ipairs(M.segment_body(lines)) do
    if seg.kind == 'raw' then
      table.insert(out, IGNORE_START)
      vim.list_extend(out, seg.lines)
      table.insert(out, IGNORE_END)
    else
      vim.list_extend(out, seg.lines)
    end
  end
  return out
end

local function collapse_prettier_ref_damage(lines)
  local out = {}
  local i = 1
  while i <= #lines do
    local line = lines[i]
    if i < #lines and line:match('^(%s*%[[^%]]+%]:)%s*$') then
      local next_line = lines[i + 1]
      if next_line:match('^%s+https?://') or next_line:match('^%s+//') then
        table.insert(out, line .. ' ' .. vim.trim(next_line))
        i = i + 2
        goto continue
      end
    end
    if i < #lines and line:match('%[[^%]]*$') and not line:match('%]%[') then
      local next_line = lines[i + 1]
      if next_line:match('%]%[[^%]]+%]') then
        table.insert(out, line .. ' ' .. vim.trim(next_line))
        i = i + 2
        goto continue
      end
    end
    table.insert(out, line)
    i = i + 1
    ::continue::
  end
  return out
end

local function split_trailing_ref_defs(lines)
  local refs = {}
  local i = #lines
  while i >= 1 do
    local line = lines[i]
    if line:match(REF_DEF) then
      table.insert(refs, 1, line)
      i = i - 1
    elseif line:match('^%s*$') and #refs > 0 then
      i = i - 1
    else
      break
    end
  end
  local body = {}
  for j = 1, i do
    body[j] = lines[j]
  end
  return body, refs
end

local function strip_transient_markers(lines)
  local out = {}
  local i = 1
  while i <= #lines do
    local line = lines[i]
    if line:match('^%s*<!%-%- prettier%-ignore%-start %-%->%s*$')
      or line:match('^%s*<!%-%- prettier%-ignore%-end %-%->%s*$')
    then
      i = i + 1
      if i <= #lines and lines[i]:match('^%s*$') then
        i = i + 1
      end
    else
      table.insert(out, line)
      i = i + 1
    end
  end
  return out
end

local function resolve_filename(filename)
  if filename and filename ~= '' then
    return filename
  end
  local bufname = vim.api.nvim_buf_get_name(0)
  if bufname ~= '' then
    return bufname
  end
  return 'buffer.md'
end

local function prettier_cmd(filename)
  return vim.fs.find({ 'node_modules/.bin/prettier', 'node_modules/.bin/prettier.cmd' }, {
    upward = true,
    path = resolve_filename(filename),
  })[1] or 'prettier'
end

--- Prettier CLI args for markdown. Default `preserve` keeps pandoc GFM paragraph boundaries stable.
function M.prettier_args(filename)
  local wrap = vim.g.markdown_prose_wrap or 'preserve'
  local args = {
    prettier_cmd(filename),
    '--parser',
    'markdown',
    '--prose-wrap',
    wrap,
    '--stdin-filepath',
    filename,
  }
  local width = vim.g.markdown_print_width
  if width ~= nil then
    args[#args + 1] = '--print-width'
    args[#args + 1] = tostring(width)
  end
  local tab = vim.g.markdown_tab_width
  if tab ~= nil then
    args[#args + 1] = '--tab-width'
    args[#args + 1] = tostring(tab)
  end
  return args
end

local function split_prettier_stdout(stdout, stdin_lines)
  if vim.trim(stdout) == '' and #stdin_lines == 0 then
    return {}
  end
  local out = vim.split(vim.trim(stdout, { trimempty = false }), '\n', { plain = true })
  if #out == 1 and out[1] == '' and #stdin_lines == 1 and stdin_lines[1] == '' then
    out = { '' }
  end
  return strip_transient_markers(out)
end

function M.prettier_format_lines(lines, filename)
  filename = resolve_filename(filename)
  local original = vim.deepcopy(lines)
  lines = collapse_prettier_ref_damage(lines)
  local body, refs = split_trailing_ref_defs(lines)
  local stdin_lines = wrap_raw_blocks(body)

  local cwd = vim.fn.fnamemodify(filename, ':p:h')
  if cwd == '' or cwd == filename then
    cwd = vim.loop.cwd()
  end

  local result = vim.system(M.prettier_args(filename), {
    cwd = cwd,
    stdin = table.concat(stdin_lines, '\n'),
    text = true,
  }):wait()

  if result.code ~= 0 then
    return false, original
  end

  local out = split_prettier_stdout(result.stdout or '', stdin_lines)

  if #refs > 0 then
    if #out > 0 and out[#out] ~= '' then
      table.insert(out, '')
    end
    vim.list_extend(out, refs)
  end
  return true, out
end

function M.formatexpr()
  local lnum = vim.v.lnum
  local count = vim.v.count
  if lnum <= 0 or count <= 0 then
    return 1
  end

  local end_lnum = lnum + count - 1
  local lines = vim.api.nvim_buf_get_lines(0, lnum - 1, end_lnum, false)
  if #lines == 0 or M.should_skip(lines) then
    return 0
  end

  local ok, out = M.prettier_format_lines(lines)
  if not ok then
    return 1
  end

  vim.api.nvim_buf_set_lines(0, lnum - 1, end_lnum, false, out)
  return 0
end

---@type conform.FileLuaFormatterConfig
M.conform = {
  meta = {
    description = 'Prettier for markdown (ref-safe preprocessing)',
  },
  format = function(_, ctx, lines, callback)
    local ok, out = M.prettier_format_lines(lines, ctx.filename)
    if not ok then
      callback('markdown prettier failed')
      return
    end
    callback(nil, out)
  end,
}

return M