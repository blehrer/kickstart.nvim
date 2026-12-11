if vim.g.vscode then
  return
end

vim.pack.add({ 'https://github.com/folke/snacks.nvim' })

local exclude_patterns = { '*.class' }
local git_delta_src = require('config.git_delta').picker_source()

local function git_delta_extra_keys(list_extra)
  local keys = {
    ['<S-CR>'] = { 'git_delta_open', mode = { 'n', 'i' }, desc = 'Open git_delta for selection' },
  }
  if list_extra then
    for k, v in pairs(list_extra) do
      keys[k] = v
    end
  end
  return {
    on_change = require('config.git_delta_hints').on_change_fn(),
    on_show = function(picker)
      require('config.git_delta_hints').on_picker_change(picker)
    end,
    actions = {
      git_delta_open = git_delta_src.actions.git_delta_open,
      git_delta_merge_base = git_delta_src.actions.git_delta_merge_base,
    },
    win = {
      input = { keys = vim.deepcopy(keys) },
      list = { keys = vim.deepcopy(keys) },
    },
  }
end

local status_extra = {
  ['<C-S-CR>'] = { 'git_delta_merge_base', mode = { 'n', 'i' }, desc = 'git_delta vs merge-base' },
}

require('snacks').setup({
  bigfile = { enabled = true, line_length = 5000 },
  dashboard = {
    enabled = true,
    sections = {
      { section = 'header' },
      { section = 'keys', gap = 1, padding = 1 },
    },
    preset = {
      keys = {
        {
          icon = ' ',
          key = 'f',
          desc = 'Find File',
          action = (":lua Snacks.dashboard.pick('files', {exclude = %s })"):format(vim.inspect(exclude_patterns)),
        },
        { icon = ' ', key = 'g', desc = 'Grep', action = ":lua Snacks.dashboard.pick('live_grep')" },
        { icon = ' ', key = 'r', desc = 'Recent Files', action = ":lua Snacks.dashboard.pick('oldfiles')" },
        {
          icon = ' ',
          key = 'c',
          desc = 'Config',
          action = ":lua Snacks.dashboard.pick('files', {cwd = vim.fn.stdpath('config')})",
        },
        { icon = ' ', key = 'q', desc = 'Quit', action = ':qa' },
      },
      header = [[

                  _)             
  __ \   \ \   /   |   __ `__ \  
  |   |   \ \ /    |   |   |   | 
 _|  _|    \_/    _|  _|  _|  _| 
                                 
                                 

        ]],
    },
  },
  explorer = { enabled = false },
  gitbrowse = {
    enabled = true,
    what = 'file', -- blob on current branch, not commit browse
    url_patterns = {
      ['gitlab%.disney%.com'] = {
        branch = '/-/tree/{branch}',
        file = '/-/blob/{branch}/{file}#L{line_start}-{line_end}',
        permalink = '/-/blob/{commit}/{file}#L{line_start}-{line_end}',
        commit = '/-/commit/{commit}',
      },
      -- github.com patterns are already in Snacks defaults; add enterprise host if needed:
      -- ['github%.example%.com'] = { ... same as github%.com ... },
    },
  },
  indent = { enabled = true },
  input = { enabled = true },
  picker = {
    enabled = true,
    ui_select = true,
    layout = { preset = 'telescope', cycle = true },
    enter = true,
    win = {
      input = {
        keys = {
          ['<Esc><Esc>'] = { 'close', mode = { 'n', 'i' }, desc = 'Close' },
        },
      },
      list = {
        keys = {
          ['<Esc><Esc>'] = { 'close', mode = { 'n', 'i' }, desc = 'Close' },
        },
      },
    },
    sources = {
      git_delta = vim.tbl_extend('force', vim.deepcopy(git_delta_src), {
        title = 'Changes',
        finder = function(opts, ctx)
          local spec = opts.git_delta or (ctx and ctx.picker.opts.git_delta)
          return spec and require('config.git_delta').items(spec) or {}
        end,
      }),
      changelist = vim.tbl_extend('force', vim.deepcopy(git_delta_src), {
        title = 'Changelist',
        finder = function(_, ctx)
          if ctx and ctx.picker then
            ctx.picker.opts.git_delta = require('config.git_delta').branch_spec()
          end
          return require('config.changelist').items()
        end,
      }),
      git_log = git_delta_extra_keys(),
      git_log_file = git_delta_extra_keys(),
      git_log_line = git_delta_extra_keys(),
      git_status = git_delta_extra_keys(status_extra),
      git_stash = git_delta_extra_keys(),
      git_branches = git_delta_extra_keys(),
      colorschemes = {
        confirm = function(picker, item)
          picker:close()
          if item then
            picker.preview.state.colorscheme = nil
            vim.schedule(function()
              vim.fn.writefile({ item.text }, vim.fn.stdpath('data') .. '/colorscheme.current')
              vim.cmd('colorscheme ' .. item.text)
            end)
          end
        end,
      },
    },
  },
  notifier = {
    enabled = true,
    style = 'minimal',
    timeout = 7000,
    -- Errors stay until dismissed; everything else lands in history too.
    keep = function(notif)
      if vim.fn.getcmdpos() > 0 then
        return true
      end
      return notif.level == 'error'
    end,
  },
  quickfile = { enabled = true },
  scope = { enabled = true },
  scroll = { enabled = false },
  statuscolumn = { enabled = true },
  words = { enabled = false },
  zen = { enabled = true },
})

vim.schedule(function()
  Snacks.input.enable()
  -- After snacks.nvim loads: patch git pickers for Oil (`oil://`) buffer names.
  require('config.snacks_git_path').apply()
end)

vim.keymap.set('n', '|', function()
  if vim.bo.filetype ~= 'snacks_dashboard' then
    Snacks.dashboard()
  end
end, { desc = 'Snacks dashboard' })

vim.keymap.set({ 'n', 'x' }, '<leader>gx', function()
  require('config.gitbrowse').open()
end, { desc = 'Copy remote file URL to clipboard' })

local toggle_terminal = function()
  Snacks.terminal.toggle()
end

vim.keymap.set({ 'n', 't' }, '<C-/>', toggle_terminal, { desc = 'Toggle terminal' })
vim.keymap.set({ 'n', 't' }, '<C-_>', toggle_terminal, { desc = 'Toggle terminal' })
vim.keymap.set('n', '<leader><del>', toggle_terminal, { desc = 'Toggle terminal' })

vim.keymap.set('n', '<leader>sh', function()
  Snacks.picker.help()
end, { desc = 'Search help' })

vim.keymap.set('n', '<leader>sk', function()
  Snacks.picker.keymaps()
end, { desc = 'Search keymaps' })

vim.keymap.set('n', '<leader>sf', function()
  Snacks.picker.files({ exclude = exclude_patterns, hidden = true })
end, { desc = 'Search files' })

vim.keymap.set('n', '<leader>su', function()
  Snacks.picker.changelist()
end, { desc = 'Search changelist files' })

vim.keymap.set('n', '<leader>ss', function()
  Snacks.picker.pickers()
end, { desc = 'Search pickers' })

vim.keymap.set('n', '<leader>sg', function()
  Snacks.picker.grep({ hidden = true })
end, { desc = 'Search grep' })

vim.keymap.set('n', '<leader>sd', function()
  Snacks.picker.diagnostics()
end, { desc = 'Search diagnostics' })

vim.keymap.set('n', '<leader>sr', function()
  Snacks.picker.resume()
end, { desc = 'Search resume' })

vim.keymap.set('n', '<leader>sn', function()
  Snacks.picker.notifications()
end, {desc = 'Search notifications'})

vim.keymap.set('n', '<leader>sl', function()
  Snacks.picker.lsp_workspace_symbols()
end, { desc = 'Search workspace symbols' })

vim.keymap.set('n', '<leader><leader>', function()
  Snacks.picker.buffers()
end, { desc = 'Search buffers' })

vim.keymap.set('n', '<Esc>', function()
  vim.cmd.nohlsearch()
end, { desc = 'Clear search highlight' })

local notifications = require('config.notifications')

-- Neovim requires an uppercase name; abbrev makes :notifications work at the prompt.
vim.api.nvim_create_user_command('Notifications', notifications.show, {
  desc = 'Notification history (like :messages)',
})
vim.cmd('cnoreabbrev notifications Notifications')
vim.cmd('cnoreabbrev noti Notifications')

vim.keymap.set('n', '<leader>un', notifications.show, { desc = 'Notification history' })

vim.keymap.set('n', '<leader>uN', function()
  Snacks.notifier.hide()
end, { desc = 'Dismiss notifications' })

require('config.ui_toggle').setup_snacks()

vim.keymap.set('n', '<leader>uc', function()
  Snacks.picker.colorschemes()
end, { desc = 'Colorscheme picker' })

vim.keymap.set('n', '<leader>uL', function()
  require('config.lsp_switcher').open()
end, { desc = 'Buffer LSP switcher (toggle/solo)' })
