--- Changelist picker preview: branch delta as hunks or full file with overlay marks.
local M = {}

local overlay = require('config.changelist_overlay')
local snacks_preview = require('snacks.picker.preview')

---@param ctx snacks.picker.preview.ctx
---@return config.git_delta.Spec?
local function spec(ctx)
  return ctx.picker.opts.git_delta
    or (ctx.item and ctx.item.git_delta)
    or require('config.git_delta').branch_spec(ctx.item and ctx.item.cwd)
end

---@param ctx snacks.picker.preview.ctx
function M.set_footer(ctx)
  require('config.git_delta_hints').file_delta(ctx.picker)
end

---@param ctx snacks.picker.preview.ctx
function M.hunks(ctx)
  local delta = spec(ctx)
  local file = ctx.item.file
  if not delta or not file then
    ctx.preview:notify('Missing file or diff range', 'error')
    return
  end
  local lines = overlay.diff_text(delta, file, nil, 3)
  if not lines or #lines == 0 then
    ctx.preview:notify('No changes in range', 'warn')
    return
  end
  ctx.item.diff = table.concat(lines, '\n')
  ctx.preview:wo({ signcolumn = 'no', number = false, relativenumber = false })
  snacks_preview.diff(ctx)
end

---@param ctx snacks.picker.preview.ctx
function M.full_file(ctx)
  local delta = spec(ctx)
  local file = ctx.item.file
  if not delta or not file then
    ctx.preview:notify('Missing file or diff range', 'error')
    return
  end

  snacks_preview.file(ctx)
  overlay.apply_delta_spec(ctx.buf, delta, file)
  ctx.preview:wo({ signcolumn = 'yes', number = true, relativenumber = false, cursorline = true })

  local lines = overlay.diff_text(delta, file, nil, 0)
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
    require('config.git_delta_hints').file_delta(picker)
  else
    picker:_show_preview()
  end
end

return M