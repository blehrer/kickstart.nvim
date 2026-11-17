--- Changelist picker preview: branch delta as hunks or full file with overlay marks.
local M = {}

local changelist = require('config.changelist')
local overlay = require('config.changelist_overlay')
local snacks_preview = require('snacks.picker.preview')

--- Preview window border footer (Snacks `win.footer` chunks).
---@param ctx snacks.picker.preview.ctx
function M.set_footer(ctx)
  local mode = ctx.picker.opts.changelist_preview or 'hunks'
  local current = mode == 'full' and 'file' or 'hunks'
  local other = mode == 'full' and 'hunks' or 'file'
  local win = ctx.preview.win
  if not win or not win:valid() then
    return
  end
  win.opts.footer = {
    { ' ', 'SnacksFooter' },
    { current, 'SnacksFooterKey' },
    { ' · ', 'SnacksFooter' },
    { '<A-v>', 'SnacksFooterKey' },
    { ' → ' .. other, 'SnacksFooterDesc' },
    { ' ', 'SnacksFooter' },
  }
  win.opts.footer_pos = 'center'
  win:update()
end

---@param ctx snacks.picker.preview.ctx
function M.hunks(ctx)
  local root = ctx.item.cwd
  local file = ctx.item.file
  if not root or not file then
    ctx.preview:notify('Missing file', 'error')
    return
  end
  local base = changelist.base(root)
  if not base then
    ctx.preview:notify('No branch base', 'warn')
    return
  end
  local lines = overlay.diff_text(root, file, base, 3)
  if not lines or #lines == 0 then
    ctx.preview:notify('No changes vs branch base', 'warn')
    return
  end
  ctx.item.diff = table.concat(lines, '\n')
  ctx.preview:wo({ signcolumn = 'no', number = false, relativenumber = false })
  snacks_preview.diff(ctx)
end

---@param ctx snacks.picker.preview.ctx
function M.full_file(ctx)
  local root = ctx.item.cwd
  local file = ctx.item.file
  if not root or not file then
    ctx.preview:notify('Missing file', 'error')
    return
  end
  local base = changelist.base(root)
  if not base then
    ctx.preview:notify('No branch base', 'warn')
    return
  end

  snacks_preview.file(ctx)
  overlay.apply_delta(ctx.buf, root, file, base)
  ctx.preview:wo({ signcolumn = 'yes', number = true, relativenumber = false, cursorline = true })

  local lines = overlay.diff_text(root, file, base, 0)
  local lnum = overlay.first_changed_lnum(overlay.parse_unified_diff(lines or {}))
  if lnum and ctx.win and vim.api.nvim_win_is_valid(ctx.win) then
    pcall(vim.api.nvim_win_set_cursor, ctx.win, { lnum, 0 })
    vim.api.nvim_win_call(ctx.win, function()
      vim.cmd('normal! zz')
    end)
  end
end

---@param ctx snacks.picker.preview.ctx
function M.show(ctx)
  local mode = ctx.picker.opts.changelist_preview or 'hunks'
  local tail = mode == 'full' and 'file' or 'hunks'
  local name = ctx.item.file and vim.fn.fnamemodify(ctx.item.file, ':t') or ''
  ctx.preview:set_title(name ~= '' and ('%s · %s'):format(name, tail) or ('Changelist · %s'):format(tail))
  if mode == 'full' then
    M.full_file(ctx)
  else
    M.hunks(ctx)
  end
  M.set_footer(ctx)
end

--- `<a-v>` in changelist picker: hunks ↔ full file preview.
---@param picker snacks.Picker
function M.toggle(picker)
  picker.opts.changelist_preview = picker.opts.changelist_preview == 'full' and 'hunks' or 'full'
  if picker.preview and picker.preview.win:valid() then
    -- Same list item: stock `show_preview` skips refresh; bypass throttle too.
    picker.preview:show(picker, { force = true })
    picker:update_titles()
  else
    picker:_show_preview()
  end
end

return M