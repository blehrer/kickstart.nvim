--- Patch Snacks git integration after `Snacks.setup` (see `plugin/30-snacks.lua`).
---
--- Upstream `snacks.picker.source.git.log` reads `nvim_buf_get_name` directly. We cannot pass
--- a path through picker opts, so Oil buffers are handled by short-lived API hooks around the
--- stock finder (same pattern snacks uses for cwd, without vendoring the module).
local M = {}

local applied = false

function M.apply()
  if applied or vim.g.vscode then
    return
  end
  applied = true

  local buf_path = require('config.buf_path')
  local snacks_git = require('snacks.git')
  local git_src = require('snacks.picker.source.git')

  local orig_get_root = snacks_git.get_root
  function snacks_git.get_root(path)
    if path == nil then
      path = 0
    end
    local resolved = buf_path.resolve(path)
    if resolved then
      path = resolved
    elseif type(path) == 'string' and path:match('^%a[%w+.-]*://') then
      -- Last resort: parent walk cannot start from `oil://…`.
      path = vim.fn.getcwd()
    end
    return orig_get_root(path)
  end

  local orig_log = git_src.log
  local nvim_buf_get_name = vim.api.nvim_buf_get_name
  local nvim_win_get_cursor = vim.api.nvim_win_get_cursor

  git_src.log = function(opts, ctx)
    local buf = ctx.filter.current_buf
    local win = ctx.filter.current_win
    local override, err = buf_path.git_log_override(buf, win, opts)

    if override == false then
      vim.schedule(function()
        Snacks.notify.warn(err or 'No git path for this buffer')
      end)
      return function() end
    end

    local restore
    local pick_opts = opts
    if override then
      local orig_name = nvim_buf_get_name
      local orig_cursor = nvim_win_get_cursor
      restore = function()
        vim.api.nvim_buf_get_name = orig_name
        vim.api.nvim_win_get_cursor = orig_cursor
      end
      -- ponytail: global API swap only for the duration of `orig_log`; restore in all exit paths.
      vim.api.nvim_buf_get_name = function(b)
        if b == buf then
          return override.path
        end
        return orig_name(b)
      end
      if override.line then
        vim.api.nvim_win_get_cursor = function(w)
          if w == win then
            return { override.line, 0 }
          end
          return orig_cursor(w)
        end
      end
      if override.file_only then
        pick_opts = vim.tbl_deep_extend('force', vim.deepcopy(opts), {
          current_line = false,
          current_file = true,
        })
      end
    end

    local ok, ret = pcall(orig_log, pick_opts, ctx)
    if restore then
      restore()
    end
    if not ok then
      error(ret)
    end
    return ret
  end

  local orig_blame = snacks_git.blame_line
  function snacks_git.blame_line(blame_opts)
    local buf = vim.api.nvim_get_current_buf()
    local name = vim.api.nvim_buf_get_name(buf)
    if not name:match('^oil://') then
      return orig_blame(blame_opts)
    end
    local target = buf_path.oil_cursor_path(buf, vim.api.nvim_get_current_win())
    if not target or target.type ~= 'file' then
      Snacks.notify.warn('Git blame line needs a file — put the cursor on a file in Oil')
      return
    end
    local root = snacks_git.get_root(target.path)
    if not root then
      Snacks.notify.warn('Not in a git repository')
      return
    end
    blame_opts = blame_opts or {}
    local count = blame_opts.count or 5
    -- Same entrypoint as upstream, but `-L` targets the file under the cursor (line 1: no source line in Oil).
    local cmd = { 'git', '-C', root, 'log', '-n', count, '-u', '-L', '1,+1:' .. target.path }
    return Snacks.terminal(cmd, vim.tbl_deep_extend('force', {
      interactive = false,
      win = { style = 'blame_line' },
    }, blame_opts))
  end
end

return M