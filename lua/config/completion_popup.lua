--- ponytail: pumborder wraps the candidate list only; the completeopt=popup doc
--- float is recreated/reset (incl. after completionItem/resolve). Re-apply border
--- and opaque Pmenu-like chrome while the pum is open (neovim#38248).
local M = {}

local augroup = vim.api.nvim_create_augroup('kickstart.completion-doc-popup', { clear = true })
local poll_timer = nil
local poll_ticks = 0
local poll_active = false
local max_poll_ticks = 50

--- Optional `vim.g.kickstart_compl_doc`:
---   fill_bg, fill_fg, border_bg, border_fg — highlight overrides (border_bg defaults to fill)
---   max_width (72) — doc float width in cells; wraps long signatures
---   max_height (0) — 0 = no cap; else limits doc lines after wrap
---   zindex (1000) — above the pum scrollbar

local function doc_hl_opts()
  local g = vim.g.kickstart_compl_doc
  if type(g) ~= 'table' then
    return {}
  end
  return g
end

local function popup_border()
  for _, opt in ipairs({ vim.o.winborder, vim.o.pumborder }) do
    if opt ~= '' and opt ~= 'none' then
      return opt
    end
  end
end

local function hl(name)
  return vim.api.nvim_get_hl(0, { name = name, link = false })
end

local function ensure_doc_hl()
  -- ponytail: init.lua runs before plugin/15-colorscheme; read palette from live groups
  local pmenu = hl('Pmenu')
  local border = hl('PmenuBorder')
  if not border.fg and not border.bg then
    border = hl('FloatBorder')
  end
  if not pmenu.bg then
    pmenu.bg = hl('Normal').bg
    pmenu.fg = pmenu.fg or hl('Normal').fg
  end
  local ov = doc_hl_opts()
  local fill_bg = ov.fill_bg or pmenu.bg
  local fill_fg = ov.fill_fg or pmenu.fg
  local border_fg = ov.border_fg or border.fg or pmenu.fg
  local border_bg = ov.border_bg or fill_bg

  if fill_bg then
    vim.api.nvim_set_hl(0, 'KickstartComplDoc', {
      fg = fill_fg,
      bg = fill_bg,
      blend = 0,
      default = true,
    })
  end
  vim.api.nvim_set_hl(0, 'KickstartComplDocBorder', {
    fg = border_fg,
    bg = border_bg,
    blend = 0,
    default = true,
  })
end

local function doc_win_ids()
  local info = vim.fn.complete_info({ 'preview_winid' })
  local winid = info.preview_winid
  if type(winid) == 'number' and winid > 0 and vim.api.nvim_win_is_valid(winid) then
    return { winid }
  end

  local pos = vim.fn.pum_getpos()
  if type(pos) ~= 'table' or type(pos.row) ~= 'number' then
    return {}
  end

  local pum_right = pos.col + pos.width
  local wins = {}
  for _, w in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    local cfg = vim.api.nvim_win_get_config(w)
    if type(cfg.row) == 'number' and type(cfg.col) == 'number' and cfg.relative ~= '' then
      if cfg.col >= pum_right - 1 and cfg.row >= pos.row - 1 and cfg.row <= pos.row + pos.height + 2 then
        wins[#wins + 1] = w
      end
    end
  end
  return wins
end

local function style_doc_win(winid)
  local ov = doc_hl_opts()
  local max_w = ov.max_width or 72
  local max_h = ov.max_height or 0
  local zindex = ov.zindex or 1000

  vim.wo[winid].winblend = 0
  vim.wo[winid].wrap = true
  vim.wo[winid].linebreak = true
  vim.wo[winid].winhighlight =
    'Normal:KickstartComplDoc,NormalFloat:KickstartComplDoc,FloatBorder:KickstartComplDocBorder,CursorLine:PmenuSel'

  local cfg = vim.api.nvim_win_get_config(winid)
  if type(cfg.relative) ~= 'string' or cfg.relative == '' then
    return
  end

  local border = popup_border()
  if border then
    cfg.border = border
  end

  if type(cfg.width) == 'number' and cfg.width > max_w then
    cfg.width = max_w
  elseif cfg.width == nil or cfg.width == 0 then
    cfg.width = max_w
  end

  cfg.zindex = math.max(cfg.zindex or 0, zindex)

  vim.api.nvim_win_set_config(winid, cfg)

  local text_h = vim.api.nvim_win_text_height(winid, {}).all
  if text_h > 0 then
    local h = max_h > 0 and math.min(text_h, max_h) or text_h
    vim.api.nvim_win_set_height(winid, h)
  end
end

local function style_doc_popup()
  if vim.fn.pumvisible() == 0 then
    return
  end
  for _, winid in ipairs(doc_win_ids()) do
    style_doc_win(winid)
    local bufnr = vim.api.nvim_win_get_buf(winid)
    require('config.colorizer_floats').attach(bufnr)
  end
end

local function stop_poll()
  poll_active = false
  poll_ticks = 0
  if poll_timer and not poll_timer:is_closing() then
    poll_timer:stop()
    poll_timer:close()
  end
  poll_timer = nil
end

local function poll_tick()
  if not poll_active then
    return
  end
  poll_ticks = poll_ticks + 1
  if poll_ticks > max_poll_ticks or vim.fn.pumvisible() == 0 then
    stop_poll()
    return
  end
  style_doc_popup()
end

local function start_poll()
  stop_poll()
  poll_active = true
  poll_ticks = 0
  poll_timer = vim.uv.new_timer()
  poll_timer:start(50, 50, function()
    vim.schedule(poll_tick)
  end)
end

local function on_complete_changed()
  style_doc_popup()
  vim.defer_fn(style_doc_popup, 30)
  start_poll()
end

--- Re-copy Pmenu / PmenuBorder into doc float groups (after colorscheme or preview).
function M.refresh_hl()
  ensure_doc_hl()
end

function M.setup()
  vim.api.nvim_create_autocmd({ 'ColorScheme', 'VimEnter' }, {
    group = augroup,
    callback = function()
      vim.schedule(ensure_doc_hl)
    end,
  })

  vim.api.nvim_create_autocmd('CompleteChanged', {
    group = augroup,
    callback = function()
      vim.schedule(on_complete_changed)
    end,
  })

  vim.api.nvim_create_autocmd({ 'CompleteDone', 'CompleteDonePre', 'InsertLeave' }, {
    group = augroup,
    callback = function()
      vim.schedule(stop_poll)
    end,
  })
end

return M
