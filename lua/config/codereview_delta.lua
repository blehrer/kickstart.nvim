--- Wire CodeReview snacks pickers to `config.git_delta` (<S-CR> on commits / files).
local M = {}

local function review_from_buf()
  local ok, diff = pcall(require, 'codereview.mr.diff')
  if not ok then
    return nil
  end
  local state = diff.get_state(vim.api.nvim_get_current_buf())
  return state and state.review
end

---@param cfg snacks.picker.Config
---@param review table?
local function attach_delta_keys(cfg, review)
  review = review or review_from_buf()
  cfg.git_delta_review = review
  cfg.on_change = require('config.git_delta_hints').on_change_fn()
  cfg.on_show = function(picker)
    require('config.git_delta_hints').on_picker_change(picker)
  end
  cfg.actions = vim.tbl_extend('force', cfg.actions or {}, {
    git_delta_open = function(picker, item)
      if not item then
        return
      end
      local rev = picker.opts.git_delta_review or review_from_buf()
      local data = item.data or item
      local spec = require('config.git_delta').spec_from_codereview(data, rev)
      if spec then
        require('config.git_delta').open(spec)
      end
    end,
  })
  local bind = { git_delta_open = { 'git_delta_open', mode = { 'n', 'i' }, desc = 'Open git_delta for MR range' } }
  cfg.win = vim.tbl_deep_extend('force', cfg.win or {}, {
    input = { keys = bind },
    list = { keys = bind },
  })
end

function M.patch_snacks_picker()
  local snacks_cr = package.loaded['codereview.picker.snacks']
  if not snacks_cr or snacks_cr._kickstart_git_delta then
    return
  end

  local orig_commits = snacks_cr.pick_commits
  snacks_cr.pick_commits = function(entries, on_select, opts)
    local captured_review = review_from_buf()
    local inner_on_select = on_select
    -- snacks pick_commits builds picker internally; wrap via replacing snacks.picker once per call
    local snacks = require('snacks')
    local orig_pick = snacks.picker
    snacks.picker = function(cfg)
      attach_delta_keys(cfg, captured_review)
      return orig_pick(cfg)
    end
    local ok, err = pcall(orig_commits, entries, inner_on_select, opts)
    snacks.picker = orig_pick
    if not ok then
      error(err)
    end
  end

  local orig_files = snacks_cr.pick_files
  snacks_cr.pick_files = function(entries, on_select)
    local captured_review = review_from_buf()
    local snacks = require('snacks')
    local orig_pick = snacks.picker
    snacks.picker = function(cfg)
      attach_delta_keys(cfg, captured_review)
      return orig_pick(cfg)
    end
    local ok, err = pcall(orig_files, entries, on_select)
    snacks.picker = orig_pick
    if not ok then
      error(err)
    end
  end

  snacks_cr._kickstart_git_delta = true
end

return M