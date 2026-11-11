local M = {}

---@class markdown_xanadu.Link
---@field kind 'link'|'embed'
---@field raw string
---@field path string
---@field heading? string
---@field block_id? string
---@field range integer[] {sr, sc, er, ec} 0-indexed

local WIKI_INNER = '(!?)%[%[([^%]%]]+)%]%]'
local MD_LINK_RE = '%[([^%]]*)%]%(([^%)]+)%)'
local MD_REF_USE_RE = '%[([^%]]*)%]%[([^%]]*)%]'
local MD_REF_DEF_RE = '^%s*%[([^%]]+)%]:%s+(.+)$'

---@param inner string
---@return string?, string?, string?
local function parse_wiki_inner_text(inner)
  inner = vim.trim(inner)
  if inner == '' then
    return
  end
  local path, tail = inner:match('^([^#^]+)(.*)$')
  if not path or path == '' then
    return
  end
  local heading = tail and tail:match('#([^%^]+)') or nil
  local block = tail and tail:match('%^([^%]]+)') or nil
  if heading == '' then
    heading = nil
  end
  if block == '' then
    block = nil
  end
  return path, heading, block
end

--- GLFM-style escaped spaces in fragment ids (`#Section\ Two`).
---@param frag string?
---@return string?
local function normalize_md_heading(frag)
  if not frag or frag == '' then
    return
  end
  return frag:gsub('\\ ', ' ')
end

---@param dest string
---@param opts? { external?: boolean }
---@return string?, string?, string?
local function parse_md_dest(dest, opts)
  opts = opts or {}
  dest = vim.trim(dest)
  if dest:match('^<.->$') then
    dest = dest:sub(2, -2)
  end
  if dest:match('^https?://') or dest:match('^mailto:') then
    if opts.external then
      return dest, nil, nil
    end
    return
  end
  if dest:match('^file://') then
    dest = dest:gsub('^file://', '')
  end
  local path, frag = dest:match('^([^#]+)#?(.*)$')
  if not path or path == '' then
    return
  end
  path = path:gsub('%?.*$', '')
  local heading = normalize_md_heading(frag ~= '' and frag or nil)
  return path, heading, nil
end

---@param lines string[]
---@return table<string, string> lowercased ref id -> dest
function M.reference_definitions(lines)
  local defs = {}
  for _, line in ipairs(lines) do
    local ref, dest = line:match(MD_REF_DEF_RE)
    if ref and dest then
      defs[ref:lower()] = vim.trim(dest)
    end
  end
  return defs
end

---@param line string
---@param row integer 0-indexed
---@return markdown_xanadu.Link[]
local function wiki_links_in_line(line, row)
  if line:find('`', 1, true) then
    line = line:gsub('`[^`]*`', '')
  end
  local links = {}
  local start = 1
  while true do
    local s, e, bang, inner = line:find(WIKI_INNER, start)
    if not s then
      break
    end
    local p, h, b = parse_wiki_inner_text(inner)
    if p then
      links[#links + 1] = {
        kind = bang == '!' and 'embed' or 'link',
        raw = line:sub(s, e),
        path = p,
        heading = h,
        block_id = b,
        range = { row, s - 1, row, e },
      }
    end
    start = e + 1
  end
  return links
end

---@param line string
---@param row integer
---@return markdown_xanadu.Link[]
local function md_links_in_line(line, row)
  if line:find('`', 1, true) then
    -- ponytail: skip lines with backticks rather than full code-span AST
    local stripped = line:gsub('`[^`]*`', '')
    line = stripped
  end
  local links = {}
  local start = 1
  while true do
    local s, e, text, dest = line:find(MD_LINK_RE, start)
    if not s then
      break
    end
    local path, heading, block = parse_md_dest(dest)
    if path then
      local kind = 'link'
      if text:match('^!') or line:sub(math.max(1, s - 1), s - 1) == '!' then
        kind = 'embed'
      end
      links[#links + 1] = {
        kind = kind,
        raw = line:sub(s, e),
        path = path,
        heading = heading,
        block_id = block,
        range = { row, s - 1, row, e },
      }
    end
    start = e + 1
  end
  return links
end

---@param line string
---@param row integer 0-indexed
---@param defs table<string, string>
---@return markdown_xanadu.Link[]
local function md_reference_links_in_line(line, row, defs)
  local links = {}
  local start = 1
  while true do
    local s, e, text, ref = line:find(MD_REF_USE_RE, start)
    if not s then
      break
    end
    if line:sub(e + 1, e + 1) == '(' then
      start = e + 1
    else
      local refid = ref ~= '' and ref or text
      local dest = defs[refid:lower()]
      if dest then
        local path, heading, block = parse_md_dest(dest, { external = true })
        if path then
          links[#links + 1] = {
            kind = 'link',
            raw = line:sub(s, e),
            path = path,
            heading = heading,
            block_id = block,
            range = { row, s - 1, row, e },
          }
        end
      end
      start = e + 1
    end
  end
  return links
end

---@param line string
---@param row integer 0-indexed
---@param col integer 0-indexed
---@return markdown_xanadu.Link?
local function md_reference_definition_at_cursor(line, row, col)
  local ref, dest = line:match(MD_REF_DEF_RE)
  if not ref or not dest then
    return
  end
  local ref_start = line:find('[', 1, true)
  if not ref_start or col < ref_start - 1 then
    return
  end
  local _, delim_end = line:find('%]:%s+', 1)
  if not delim_end then
    return
  end
  local url_start = delim_end + 1
  local path, heading, block = parse_md_dest(dest, { external = true })
  if not path then
    return
  end
  local trimmed = vim.trim(dest)
  local e = url_start + #trimmed - 1
  return {
    kind = 'link',
    raw = line,
    path = path,
    heading = heading,
    block_id = block,
    -- whole `[id]: dest` line (gx on label or URL)
    range = { row, ref_start - 1, row, e },
  }
end

--- Definition lines are only link targets when the paragraph above ends (blank line).
--- ponytail: reference_definitions still scans them for gx; Marksman/CM need the blank line.

---@param bufnr integer
---@return markdown_xanadu.Link[]
function M.links_in_buffer(bufnr)
  bufnr = bufnr or 0
  local lines = vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)
  local defs = M.reference_definitions(lines)
  local links = {}
  local in_fence = false
  for row, line in ipairs(lines) do
    if line:match('^```') then
      in_fence = not in_fence
    elseif not in_fence then
      vim.list_extend(links, wiki_links_in_line(line, row - 1))
      vim.list_extend(links, md_links_in_line(line, row - 1))
      vim.list_extend(links, md_reference_links_in_line(line, row - 1, defs))
    end
  end
  return links
end

---@param bufnr integer
---@param row integer 0-indexed
---@param col integer 0-indexed
---@return markdown_xanadu.Link?
function M.link_at_cursor(bufnr, row, col)
  bufnr = bufnr or 0
  local line = vim.api.nvim_buf_get_lines(bufnr, row, row + 1, false)[1] or ''
  local in_fence = false
  local prior_lines = vim.api.nvim_buf_get_lines(bufnr, 0, row + 1, false)
  for _, l in ipairs(prior_lines) do
    if l:match('^```') then
      in_fence = not in_fence
    end
  end
  if in_fence then
    return
  end

  local lines = vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)
  local defs = M.reference_definitions(lines)
  local candidates = {}
  vim.list_extend(candidates, wiki_links_in_line(line, row))
  vim.list_extend(candidates, md_links_in_line(line, row))
  vim.list_extend(candidates, md_reference_links_in_line(line, row, defs))
  local def_link = md_reference_definition_at_cursor(line, row, col)
  if def_link then
    candidates[#candidates + 1] = def_link
  end

  for _, link in ipairs(candidates) do
    local sr, sc, er, ec = link.range[1], link.range[2], link.range[3], link.range[4]
    if row == sr and col >= sc and (row < er or col < ec) then
      return link
    end
  end
end

---@param link markdown_xanadu.Link
---@return string
function M.link_label(link)
  local label = link.path
  if link.heading then
    label = label .. '#' .. link.heading
  end
  if link.block_id then
    label = label .. '^' .. link.block_id
  end
  return label
end

---@param link markdown_xanadu.Link
---@return string
function M.link_id(link)
  return ('%s:%d:%d:%s'):format(link.kind, link.range[1], link.range[2], M.link_label(link))
end

---@param line string
---@param col integer 0-indexed
---@return string? ref id (lowercase) when cursor is on `[text][ref]` use syntax
local function reference_use_refid_at_cursor(line, col)
  local start = 1
  while true do
    local s, e, text, ref = line:find(MD_REF_USE_RE, start)
    if not s then
      return
    end
    if line:sub(e + 1, e + 1) == '(' then
      start = e + 1
    else
      local sc = s - 1
      if col >= sc and col < e then
        local refid = ref ~= '' and ref or text
        if refid ~= '' then
          return refid:lower()
        end
      end
      start = e + 1
    end
  end
end

---@param lines string[]
---@param refid string
---@return integer? def_line 1-based, integer? def_col 1-based
function M.reference_definition_position(lines, refid)
  refid = refid:lower()
  for i, l in ipairs(lines) do
    local label = l:match(MD_REF_DEF_RE)
    if label and label:lower() == refid then
      local bracket = l:find('[', 1, true)
      return i, bracket
    end
  end
end

--- `gd` on reference use → definition line; on definition line → no-op.
---@param bufnr integer
---@param row integer 0-indexed
---@param col integer 0-indexed
---@return boolean handled
function M.go_reference_definition(bufnr, row, col)
  bufnr = bufnr or 0
  local line = vim.api.nvim_buf_get_lines(bufnr, row, row + 1, false)[1] or ''

  if line:match(MD_REF_DEF_RE) and md_reference_definition_at_cursor(line, row, col) then
    return true
  end

  local refid = reference_use_refid_at_cursor(line, col)
  if not refid then
    return false
  end

  local lines = vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)
  local def_line, def_col = M.reference_definition_position(lines, refid)
  if not def_line then
    vim.notify('markdown gd: no definition for [' .. refid .. ']', vim.log.levels.INFO)
    return true
  end

  local cur_row = row + 1
  if cur_row == def_line and col + 1 >= (def_col or 1) then
    return true
  end

  vim.api.nvim_win_set_cursor(0, { def_line, def_col or 1 })
  vim.cmd('normal! zt')
  return true
end

return M
