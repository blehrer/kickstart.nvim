local M = {}

local toggle_names = {
  spelling = 'Spelling',
  wrap = 'Wrap',
  diagnostics = 'Diagnostics',
  treesitter = 'Treesitter Highlight',
  inlay_hints = 'Inlay Hints',
  dim = 'Dim',
  changelist_overlay = 'Upstream Sign Column',
}

M.toggle_names = toggle_names

---@param key string toggle_names key
---@param extra snacks.toggle.Opts
local function toggle_opts(key, extra)
  return vim.tbl_extend('force', { name = toggle_names[key], id = key }, extra)
end

local function notify_state(key, state)
  vim.notify(toggle_names[key] .. (state and ': on' or ': off'), vim.log.levels.INFO)
end

--- Any diff window in the current tab means we're in a diff/merge layout.
function M.in_diff_session()
  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    if vim.wo[win].diff then
      return true
    end
  end
  return false
end

function M.target_wins()
  if M.in_diff_session() then
    return vim.api.nvim_tabpage_list_wins(0)
  end
  return { vim.api.nvim_get_current_win() }
end

function M.target_bufs()
  local seen = {}
  local bufs = {}
  for _, win in ipairs(M.target_wins()) do
    local buf = vim.api.nvim_win_get_buf(win)
    if not seen[buf] then
      seen[buf] = true
      bufs[#bufs + 1] = buf
    end
  end
  return bufs
end

function M.set_winopt(option, value)
  for _, win in ipairs(M.target_wins()) do
    vim.api.nvim_set_option_value(option, value, { win = win })
  end
end

function M.setup_snacks()
  Snacks.toggle(toggle_opts('spelling', {
    get = function()
      return vim.wo.spell
    end,
    set = function(state)
      M.set_winopt('spell', state)
    end,
  })):map('<leader>us')

  Snacks.toggle(toggle_opts('wrap', {
    get = function()
      return vim.wo.wrap
    end,
    set = function(state)
      M.set_winopt('wrap', state)
    end,
  })):map('<leader>uw')

  Snacks.toggle.diagnostics(toggle_opts('diagnostics', {})):map('<leader>ud')

  Snacks.toggle(toggle_opts('treesitter', {
    get = function()
      return vim.b.ts_highlight
    end,
    set = function(state)
      for _, buf in ipairs(M.target_bufs()) do
        if vim.bo[buf].buftype == '' then
          vim.treesitter[state and 'start' or 'stop'](buf)
        end
      end
    end,
  })):map('<leader>uT')

  Snacks.toggle(toggle_opts('inlay_hints', {
    get = function()
      return vim.lsp.inlay_hint.is_enabled({ bufnr = 0 })
    end,
    set = function(state)
      for _, buf in ipairs(M.target_bufs()) do
        vim.lsp.inlay_hint.enable(state, { bufnr = buf })
      end
    end,
  })):map('<leader>uh')

  Snacks.toggle(toggle_opts('dim', {
    get = function()
      return Snacks.dim.enabled
    end,
    set = function(state)
      if state then
        Snacks.dim.enable()
      else
        Snacks.dim.disable()
      end
    end,
  })):map('<leader>uD')

  require('config.gutter').setup_toggle()
  require('format.save_toggle').setup_toggle()

  Snacks.toggle(toggle_opts('changelist_overlay', {
    get = function()
      return require('config.changelist_overlay').is_enabled()
    end,
    set = function(state)
      local overlay = require('config.changelist_overlay')
      if state then
        overlay.enable()
      else
        overlay.disable()
      end
    end,
    notify = function(state)
      notify_state('changelist_overlay', state)
    end,
  })):map('<leader>uu')
end

return M
