local M = {}

local changelist = require('config.changelist')
local ns = vim.api.nvim_create_namespace('kickstart.changelist')
local group = vim.api.nvim_create_augroup('kickstart.changelist_overlay', { clear = true })

local cache ---@type table<number, string>

local hl = {
  KickstartChangeListLine = { bg = '#3a2a4a', default = true },
  KickstartChangeListAdd = { fg = '#7fd68e', bold = true, default = true },
  KickstartChangeListChange = { fg = '#78b9ff', bold = true, default = true },
  KickstartChangeListDel = { fg = '#f4776e', bold = true, default = true },
}

local function setup_hl()
  for name, spec in pairs(hl) do
    vim.api.nvim_set_hl(0, name, spec)
  end
end

local function git(root, ...)
  local res = vim.system({ 'git', '-C', root, '-c', 'core.quotepath=off', ... }, { text = true }):wait()
  if res.code ~= 0 then
    return nil
  end
  return vim.split(res.stdout, '\n', { trimempty = true })
end

local function git_root(path)
  if vim.g.snacks or package.loaded['snacks'] then
    local ok, root = pcall(function()
      return Snacks.git.get_root(path)
    end)
    if ok and root then
      return root
    end
  end
  return require('facets.anchor').git_toplevel(path)
end

--- Map unified diff (`-U0`) to current-buffer line numbers.
---@param lines string[]
---@return { lnum: integer, kind: string, sign?: boolean }[]
function M.parse_unified_diff(lines)
  local out = {}
  local i = 1
  while i <= #lines do
    local new_start, new_count = lines[i]:match('^@@ .- %+(%d+),(%d+)')
    if not new_start then
      new_start = lines[i]:match('^@@ .- %+(%d+)')
      new_count = new_start and '1' or nil
    end
    if new_start then
      local new_lnum = tonumber(new_start) --[[@as integer]]
      i = i + 1
      local had_minus = false
      local hunk = {}
      while i <= #lines and not lines[i]:match('^@@ ') do
        local ch = lines[i]:sub(1, 1)
        if ch == '+' then
          hunk[#hunk + 1] = { lnum = new_lnum, kind = had_minus and 'change' or 'add' }
          new_lnum = new_lnum + 1
        elseif ch == '-' then
          had_minus = true
        elseif ch == ' ' then
          new_lnum = new_lnum + 1
        end
        i = i + 1
      end
      if #hunk == 0 and had_minus then
        hunk[1] = { lnum = math.max(tonumber(new_start), 1), kind = 'del' }
      elseif #hunk == 0 and tonumber(new_count or '0') == 0 and had_minus then
        hunk[1] = { lnum = math.max(tonumber(new_start), 1), kind = 'del' }
      end
      if #hunk > 0 then
        hunk[1].sign = true
        vim.list_extend(out, hunk)
      end
    else
      i = i + 1
    end
  end
  return out
end

---@param root string|config.git_delta.Spec
---@param relpath string
---@param base? string
---@param unified? integer
---@return string[]?
function M.diff_text(root, relpath, base, unified)
  if type(root) == 'table' then
    return require('config.git_delta').diff_lines(root, relpath, unified)
  end
  if not base then
    return nil
  end
  unified = unified == nil and 0 or unified
  return git(root, 'diff', ('-U%d'):format(unified), base, '--', relpath)
end

local function sign_kind(kind)
  if kind == 'add' then
    return '▎', 'KickstartChangeListAdd'
  end
  if kind == 'del' then
    return '┆', 'KickstartChangeListDel'
  end
  return '▎', 'KickstartChangeListChange'
end

local function cache_key(buf, root, base, relpath)
  local path = root .. '/' .. relpath
  local stat = vim.uv.fs_stat(path)
  local mtime = stat and stat.mtime or 0
  return table.concat({ root, base, relpath, tostring(mtime) }, '\0')
end

local function clear_buf(buf)
  if vim.api.nvim_buf_is_valid(buf) then
    vim.api.nvim_buf_clear_namespace(buf, ns, 0, -1)
  end
end

local function apply(buf, rows)
  local signed = {}
  for _, row in ipairs(rows) do
    local lnum = row.lnum
    if lnum >= 1 and lnum <= vim.api.nvim_buf_line_count(buf) then
      if row.sign == true and not signed[lnum] then
        signed[lnum] = true
        local text, hl_group = sign_kind(row.kind)
        vim.api.nvim_buf_set_extmark(buf, ns, lnum - 1, 0, {
          sign_text = text,
          sign_hl_group = hl_group,
          priority = 200,
        })
      end
      vim.api.nvim_buf_set_extmark(buf, ns, lnum - 1, 0, {
        line_hl_group = 'KickstartChangeListLine',
        priority = 50,
      })
    end
  end
end

--- Extmarks + signs on any buffer (including Snacks preview scratch bufs).
---@param buf integer
---@param spec config.git_delta.Spec
---@param relpath string
function M.apply_delta_spec(buf, spec, relpath)
  setup_hl()
  if not vim.api.nvim_buf_is_valid(buf) then
    return
  end
  clear_buf(buf)
  local lines = M.diff_text(spec, relpath, nil, 0)
  if not lines or #lines == 0 then
    return
  end
  apply(buf, M.parse_unified_diff(lines))
end

---@param buf integer
---@param root string
---@param relpath string
---@param base string
function M.apply_delta(buf, root, relpath, base)
  M.apply_delta_spec(buf, { root = root, base = base }, relpath)
end

---@param rows { lnum: integer }[]
---@return integer?
function M.first_changed_lnum(rows)
  for _, row in ipairs(rows) do
    if row.lnum and row.lnum >= 1 then
      return row.lnum
    end
  end
end

function M.is_enabled()
  return vim.g.changelist_overlay == true
end

function M.refresh(buf)
  if not M.is_enabled() then
    return
  end
  buf = buf or vim.api.nvim_get_current_buf()
  if vim.bo[buf].buftype ~= '' or vim.b[buf].changelist_overlay_skip then
    return
  end
  local abspath = vim.api.nvim_buf_get_name(buf)
  if abspath == '' then
    return
  end
  local root = git_root(abspath)
  if not root then
    return
  end
  local relpath = abspath:sub(#root + 2)
  local base = changelist.base(root)
  if not base then
    clear_buf(buf)
    return
  end
  cache = cache or {}
  local key = cache_key(buf, root, base, relpath)
  if cache[buf] == key then
    return
  end
  clear_buf(buf)
  local lines = M.diff_text(root, relpath, base)
  if not lines or #lines == 0 then
    cache[buf] = key
    return
  end
  apply(buf, M.parse_unified_diff(lines))
  cache[buf] = key
end

local function refresh_all()
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    if vim.api.nvim_buf_is_loaded(buf) then
      M.refresh(buf)
    end
  end
end

local function clear_all()
  cache = {}
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    clear_buf(buf)
  end
end

local function setup_autocmds()
  vim.api.nvim_clear_autocmds({ group = group })
  vim.api.nvim_create_autocmd({ 'BufReadPost', 'BufWinEnter', 'BufWritePost', 'FileChangedShellPost' }, {
    group = group,
    callback = function(ev)
      if M.is_enabled() then
        M.refresh(ev.buf)
      end
    end,
  })
end

function M.enable()
  setup_hl()
  vim.g.changelist_overlay = true
  setup_autocmds()
  cache = {}
  refresh_all()
  vim.cmd.redrawstatus()
end

function M.disable()
  vim.g.changelist_overlay = false
  vim.api.nvim_clear_autocmds({ group = group })
  clear_all()
  vim.cmd.redrawstatus()
end

function M.toggle()
  if M.is_enabled() then
    M.disable()
  else
    M.enable()
  end
end

return M
