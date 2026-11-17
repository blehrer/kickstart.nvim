local M = {}

local function git(root, ...)
  local res = vim.system({ 'git', '-C', root, '-c', 'core.quotepath=off', ... }, { text = true }):wait()
  if res.code ~= 0 then
    return nil
  end
  return vim.split(res.stdout, '\n', { trimempty = true })
end

--- Revision a branch diverged from (upstream if set, else oldest reflog entry on the branch).
---@param root string
---@param branch? string defaults to HEAD branch
---@return string?
function M.base(root, branch)
  branch = branch or (git(root, 'symbolic-ref', '--quiet', '--short', 'HEAD') or {})[1]
  if not branch then
    return nil
  end
  local up = ('refs/heads/%s@{upstream}'):format(branch)
  if git(root, 'rev-parse', '--verify', '--quiet', up) then
    return up
  end
  if branch == (git(root, 'symbolic-ref', '--quiet', '--short', 'HEAD') or {})[1]
    and git(root, 'rev-parse', '--verify', '--quiet', '@{upstream}')
  then
    return '@{upstream}'
  end
  -- ponytail: the oldest reflog entry is the branch's creation point. Ceilings: gc expires reflog
  -- entries (90 days by default), and a rebase onto newer main pulls main's commits into range.
  -- Upgrade path: fall back to `git merge-base HEAD origin/HEAD`.
  local log = git(root, 'reflog', 'show', '--format=%H', 'refs/heads/' .. branch)
  return log and log[#log]
end

--- Files touched since `base` on the branch's own commits (no merges), plus uncommitted work.
--- Paths are relative to `root`; deleted files are dropped.
---@return string[]?, string?
function M.files(root)
  local base = M.base(root)
  if not base then
    return nil
  end
  local seen, files = {}, {}
  local function add(list)
    for _, f in ipairs(list or {}) do
      if not seen[f] and vim.uv.fs_stat(root .. '/' .. f) then
        seen[f] = true
        files[#files + 1] = f
      end
    end
  end
  add(git(root, 'diff', '--name-only', 'HEAD'))
  add(git(root, 'ls-files', '--others', '--exclude-standard'))
  add(git(root, 'log', '--first-parent', '--no-merges', '--format=', '--name-only', base .. '..HEAD'))
  return files, base
end

--- Snacks changelist finder (branch worktree delta).
function M.items()
  local spec = require('config.git_delta').branch_spec()
  if not spec then
    vim.notify('Changelist: not in a git repo', vim.log.levels.WARN)
    return {}
  end
  return require('config.git_delta').items(spec)
end

return M
