--- Preview (or list) border footers for git_delta-related Snacks pickers.
local M = {}

---@param win snacks.win?
---@param parts (string|{ [1]: string, [2]?: string })[]
function M.apply_footer(win, parts)
  if not win or not win.valid or not win:valid() then
    return
  end
  local footer = { { ' ', 'SnacksFooter' } }
  for _, part in ipairs(parts) do
    if type(part) == 'string' then
      footer[#footer + 1] = { part, 'SnacksFooterDesc' }
    else
      footer[#footer + 1] = { part[1], part[2] or 'SnacksFooterDesc' }
    end
  end
  footer[#footer + 1] = { ' ', 'SnacksFooter' }
  win.opts.footer = footer
  win.opts.footer_pos = 'center'
  win:update()
end

--- git_delta / changelist file preview (hunks vs full file).
---@param picker snacks.Picker
function M.file_delta(picker)
  if not picker.preview or not picker.preview.win:valid() then
    return
  end
  local mode = picker.opts.changelist_preview or 'hunks'
  local current = mode == 'full' and 'file' or 'hunks'
  local other = mode == 'full' and 'hunks' or 'file'
  local open_hint = mode == 'full' and ' open (plain)' or ' open + overlay'
  M.apply_footer(picker.preview.win, {
    { current, 'SnacksFooterKey' },
    ' · ',
    { '<A-v>', 'SnacksFooterKey' },
    ' → ' .. other,
    ' · ',
    { '<CR>', 'SnacksFooterKey' },
    open_hint,
  })
end

local parent_hints = {
  git_log = {
    { '<S-CR>', 'SnacksFooterKey' },
    ' changed files',
    ' · ',
    { '<CR>', 'SnacksFooterKey' },
    ' checkout',
  },
  git_log_file = {
    { '<S-CR>', 'SnacksFooterKey' },
    ' commit files',
    ' · ',
    { '<CR>', 'SnacksFooterKey' },
    ' checkout',
  },
  git_log_line = {
    { '<S-CR>', 'SnacksFooterKey' },
    ' commit files',
    ' · ',
    { '<CR>', 'SnacksFooterKey' },
    ' checkout',
  },
  git_status = {
    { '<S-CR>', 'SnacksFooterKey' },
    ' vs HEAD',
    ' · ',
    { '<C-S-CR>', 'SnacksFooterKey' },
    ' merge-base',
    ' · ',
    { '<CR>', 'SnacksFooterKey' },
    ' open',
  },
  git_stash = {
    { '<S-CR>', 'SnacksFooterKey' },
    ' stash files',
    ' · ',
    { '<CR>', 'SnacksFooterKey' },
    ' apply',
  },
  git_branches = {
    { '<S-CR>', 'SnacksFooterKey' },
    ' branch delta',
    ' · ',
    { '<CR>', 'SnacksFooterKey' },
    ' checkout',
  },
}

--- Snacks git pickers that delegate to git_delta on `<S-CR>`.
---@param picker snacks.Picker
function M.parent_git(picker)
  local src = picker.opts.source
  local hints = src and parent_hints[src]
  if not hints or not picker.preview or not picker.preview.win:valid() then
    return
  end
  M.apply_footer(picker.preview.win, hints)
end

--- CodeReview commit / file pickers (preview if present, else list).
---@param picker snacks.Picker
function M.codereview(picker)
  local win = picker.preview and picker.preview.win:valid() and picker.preview.win or picker.list.win
  if not win or not win:valid() then
    return
  end
  M.apply_footer(win, {
    { '<S-CR>', 'SnacksFooterKey' },
    ' git_delta',
    ' · ',
    { '<CR>', 'SnacksFooterKey' },
    ' original action',
  })
end

--- Route footers after the preview buffer updates.
---@param picker snacks.Picker
function M.on_picker_change(picker)
  if not picker or picker.closed then
    return
  end
  -- Run after Snacks finishes preview render (on_change fires before preview:show).
  vim.schedule(function()
    vim.schedule(function()
      if picker.closed then
        return
      end
      local src = picker.opts.source or ''
      if src == 'git_delta' or src == 'changelist' then
        M.file_delta(picker)
        return
      end
      if picker.opts.git_delta_review then
        M.codereview(picker)
        return
      end
      if parent_hints[src] then
        M.parent_git(picker)
      end
    end)
  end)
end

--- Pickers that always get `on_change` hints (merge into source opts).
function M.on_change_fn()
  return function(picker)
    M.on_picker_change(picker)
  end
end

return M