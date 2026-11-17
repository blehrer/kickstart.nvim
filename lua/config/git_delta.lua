--- Git revision-range → file list + per-file diff for Snacks pickers.
---
--- A **spec** is `{ root, base, head?, include_worktree?, title? }`.
--- * Worktree view (`<leader>su`): `base` = branch fork point, no `head` → `git diff base` vs working tree.
--- * Commit / range (from git log): `base..head` → trees at two commits.
local M = {}

local EMPTY_TREE = '4b825dc642cb6eb9a060e54bf8d69288fbee4904'

---@class config.git_delta.Spec
---@field root string git toplevel
---@field base string left revision (often parent or fork point)
---@field head? string right revision; omit for worktree diff against `base`
---@field include_worktree? boolean branch changelist (fork + uncommitted)
---@field paths? string[] limit to these paths (status / MR file)
---@field title? string picker title

local function git(root, ...)
  local res = vim.system({ 'git', '-C', root, '-c', 'core.quotepath=off', ... }, { text = true }):wait()
  if res.code ~= 0 then
    return nil
  end
  return vim.split(res.stdout, '\n', { trimempty = true })
end

---@param root string
---@param commit string
---@return string
function M.parent(root, commit)
  local out = git(root, 'rev-parse', '-q', commit .. '^')
  return (out and out[1]) or EMPTY_TREE
end

---@param spec config.git_delta.Spec
---@param unified? integer
---@param relpath string
---@return string[]?
function M.diff_lines(spec, relpath, unified)
  if not spec or not spec.base then
    return nil
  end
  unified = unified == nil and 0 or unified
  local u = ('-U%d'):format(unified)
  if spec.head and spec.head ~= '' then
    return git(spec.root, 'diff', u, spec.base .. '..' .. spec.head, '--', relpath)
  end
  return git(spec.root, 'diff', u, spec.base, '--', relpath)
end

---@param spec config.git_delta.Spec
---@return snacks.picker.finder.Item[]|{}
function M.items(spec)
  if not spec or not spec.root or not spec.base then
    return {}
  end
  local seen, files = {}, {}
  local function add(list)
    for _, f in ipairs(list or {}) do
      if not seen[f] and vim.uv.fs_stat(spec.root .. '/' .. f) then
        seen[f] = true
        files[#files + 1] = f
      end
    end
  end

  if spec.paths then
    for _, f in ipairs(spec.paths) do
      add({ f })
    end
  elseif spec.include_worktree then
    local changelist = require('config.changelist')
    local paths, _ = changelist.files(spec.root)
    if not paths then
      return {}
    end
    for _, f in ipairs(paths) do
      add({ f })
    end
  elseif spec.head and spec.head ~= '' then
    add(git(spec.root, 'diff', '--name-only', spec.base .. '..' .. spec.head))
  elseif spec.base == 'HEAD' then
    add(git(spec.root, 'diff', '--name-only', 'HEAD'))
    add(git(spec.root, 'diff', '--name-only', '--cached', 'HEAD'))
    add(git(spec.root, 'ls-files', '--others', '--exclude-standard'))
  else
    add(git(spec.root, 'diff', '--name-only', spec.base))
  end

  return vim.tbl_map(function(f)
    return { text = f, file = f, cwd = spec.root, git_delta = spec }
  end, files)
end

--- Branch changelist spec (`<leader>su`).
---@param root? string
---@return config.git_delta.Spec?
function M.branch_spec(root)
  if not root and (vim.g.snacks or package.loaded['snacks']) then
    root = Snacks.git.get_root()
  end
  if not root then
    return nil
  end
  local base = require('config.changelist').base(root)
  if not base then
    return nil
  end
  return {
    root = root,
    base = base,
    include_worktree = true,
    title = 'Changelist',
  }
end

---@param root string
---@return string?
function M.merge_base_head(root)
  local out = git(root, 'merge-base', 'HEAD', '@{upstream}')
  if out and out[1] then
    return out[1]
  end
  if git(root, 'rev-parse', '--verify', '--quiet', 'origin/HEAD') then
    out = git(root, 'merge-base', 'HEAD', 'origin/HEAD')
  end
  return out and out[1]
end

--- Working tree + index vs `HEAD`, or vs merge-base..`HEAD`.
---@param picker snacks.Picker
---@param item? snacks.picker.Item
---@param against 'HEAD'|'merge_base'
---@return config.git_delta.Spec?
function M.spec_from_status(picker, item, against)
  local selected = picker:selected({ fallback = true })
  if item and #selected == 0 then
    selected = { item }
  end
  local root = (item and item.cwd) or Snacks.git.get_root()
  if not root then
    return nil
  end
  local paths = {}
  for _, it in ipairs(selected) do
    if it.file then
      paths[#paths + 1] = it.file
    end
  end
  if against == 'merge_base' then
    local base = M.merge_base_head(root)
    if not base then
      vim.notify('No merge-base for HEAD', vim.log.levels.WARN)
      return nil
    end
    return {
      root = root,
      base = base,
      head = 'HEAD',
      paths = #paths > 0 and paths or nil,
      title = #paths > 0 and 'Status (merge-base)' or 'Status vs merge-base',
    }
  end
  return {
    root = root,
    base = 'HEAD',
    paths = #paths > 0 and paths or nil,
    title = #paths > 0 and 'Status (file)' or 'Status vs HEAD',
  }
end

---@param item snacks.picker.Item
---@return config.git_delta.Spec?
function M.spec_from_stash(item)
  if not item or not item.commit then
    return nil
  end
  local root = item.cwd or Snacks.git.get_root()
  if not root then
    return nil
  end
  local label = item.stash or item.commit:sub(1, 7)
  return {
    root = root,
    base = M.parent(root, item.commit),
    head = item.commit,
    title = 'Stash ' .. label,
  }
end

---@param picker snacks.Picker
---@param item snacks.picker.Item
---@return config.git_delta.Spec?
function M.spec_from_branch(picker, item)
  if not item or not item.branch or item.detached then
    vim.notify('Pick a local branch name (not detached)', vim.log.levels.WARN)
    return nil
  end
  local root = item.cwd or Snacks.git.get_root()
  local base = require('config.changelist').base(root, item.branch)
  if not base or not item.commit then
    vim.notify('No fork point for branch', vim.log.levels.WARN)
    return nil
  end
  return {
    root = root,
    base = base,
    head = item.commit,
    title = 'Branch ' .. item.branch,
  }
end

--- CodeReview commit / file picker `item.data` entry.
---@param entry table
---@param review table?
---@return config.git_delta.Spec?
function M.spec_from_codereview(entry, review)
  if not review or not review.base_sha or not review.head_sha then
    vim.notify('MR SHAs unavailable (open diff from CodeReview)', vim.log.levels.WARN)
    return nil
  end
  local root = Snacks.git.get_root() or vim.fn.getcwd()
  if entry.type == 'all' then
    return {
      root = root,
      base = review.base_sha,
      head = review.head_sha,
      title = 'MR (full)',
    }
  end
  if entry.type == 'since_last_review' and entry.from_sha then
    return {
      root = root,
      base = entry.from_sha,
      head = review.head_sha,
      title = 'Since last review',
    }
  end
  if entry.type == 'commit' and entry.sha then
    return {
      root = root,
      base = M.parent(root, entry.sha),
      head = entry.sha,
      title = 'Commit ' .. entry.sha:sub(1, 7),
    }
  end
  if entry.file_path then
    return {
      root = root,
      base = review.base_sha,
      head = review.head_sha,
      paths = { entry.file_path },
      title = vim.fn.fnamemodify(entry.file_path, ':t'),
    }
  end
  return nil
end

--- Dispatch from Snacks `picker.opts.source`.
---@param picker snacks.Picker
---@param item? snacks.picker.Item
---@return config.git_delta.Spec?
function M.spec_from_picker(picker, item)
  local src = picker.opts.source or ''
  if src == 'git_status' then
    return M.spec_from_status(picker, item, 'HEAD')
  end
  if src == 'git_stash' then
    return item and M.spec_from_stash(item)
  end
  if src == 'git_branches' then
    return item and M.spec_from_branch(picker, item)
  end
  if src == 'git_log' or src == 'git_log_file' or src == 'git_log_line' then
    return M.spec_from_commits(picker, item)
  end
  if picker.opts.git_delta_review and item then
    return M.spec_from_codereview(item.data or item, picker.opts.git_delta_review)
  end
  return M.spec_from_commits(picker, item)
end

--- Build spec from git log picker selection. List order is newest-first.
---@param picker snacks.Picker
---@param item? snacks.picker.Item
---@return config.git_delta.Spec?
function M.spec_from_commits(picker, item)
  local selected = picker:selected({ fallback = true })
  if item and #selected == 0 then
    selected = { item }
  end
  local commits = {}
  local root ---@type string?
  for _, it in ipairs(selected) do
    if it.commit then
      commits[#commits + 1] = it.commit
      root = root or it.cwd
    end
  end
  if #commits == 0 then
    return nil
  end
  root = root or Snacks.git.get_root()
  if not root then
    return nil
  end

  if #commits == 1 then
    local c = commits[1]
    return {
      root = root,
      base = M.parent(root, c),
      head = c,
      title = 'Commit ' .. c:sub(1, 7),
    }
  end

  local newest, oldest = commits[1], commits[#commits]
  return {
    root = root,
    base = M.parent(root, oldest),
    head = newest,
    title = ('Commits %s…%s'):format(oldest:sub(1, 7), newest:sub(1, 7)),
  }
end

--- Shared Snacks source fields (preview, keys, confirm).
function M.picker_source()
  return {
    format = 'file',
    sort = { fields = { 'score:desc', 'idx' } },
    on_change = require('config.git_delta_hints').on_change_fn(),
    on_show = function(picker)
      require('config.git_delta_hints').on_picker_change(picker)
    end,
    changelist_preview = 'hunks',
    preview = function(ctx)
      require('config.changelist_preview').show(ctx)
    end,
    actions = {
      changelist_preview_toggle = function(picker)
        require('config.changelist_preview').toggle(picker)
      end,
      git_delta_open = function(picker, item)
        local spec = M.spec_from_picker(picker, item)
        if not spec then
          vim.notify('Nothing to show in git_delta', vim.log.levels.WARN)
          return
        end
        M.open(spec)
      end,
      git_delta_merge_base = function(picker, item)
        local spec = M.spec_from_status(picker, item, 'merge_base')
        if spec then
          M.open(spec)
        end
      end,
    },
    confirm = function(picker, picked, action)
      if not picked then
        return
      end
      require('snacks.picker.actions').jump(picker, picked, action or {})
      -- Full-file preview is for reading the buffer; hunks mode implies overlay review.
      if (picker.opts.changelist_preview or 'hunks') ~= 'full' then
        require('config.changelist_overlay').enable()
        vim.schedule(function()
          require('config.changelist_overlay').refresh(0)
        end)
      end
    end,
    win = {
      input = {
        keys = {
          ['<a-v>'] = { 'changelist_preview_toggle', mode = { 'n', 'i' }, desc = 'Preview: hunks / file' },
        },
      },
      list = {
        keys = {
          ['<a-v>'] = { 'changelist_preview_toggle', mode = { 'n', 'i' }, desc = 'Preview: hunks / file' },
          ['<S-CR>'] = { 'git_delta_open', mode = { 'n', 'i' }, desc = 'Open git_delta for selection' },
        },
      },
      preview = {
        keys = {
          ['<a-v>'] = { 'changelist_preview_toggle', mode = { 'n', 'i' }, desc = 'Preview: hunks / file' },
        },
      },
    },
  }
end

---@param spec config.git_delta.Spec
---@param pick_opts? snacks.picker.Config
function M.open(spec, pick_opts)
  if not spec or not spec.root or not spec.base then
    vim.notify('git_delta: invalid spec', vim.log.levels.WARN)
    return
  end
  if #M.items(spec) == 0 then
    vim.notify('No changed files in range', vim.log.levels.INFO)
    return
  end
  pick_opts = vim.tbl_extend('force', M.picker_source(), {
    source = 'git_delta',
    title = spec.title or 'Changes',
    git_delta = spec,
    finder = function(pick, ctx)
      local s = pick.git_delta or (ctx and ctx.picker.opts.git_delta)
      return s and M.items(s) or {}
    end,
  }, pick_opts or {})
  Snacks.picker.pick('git_delta', pick_opts)
end

return M