if vim.g.vscode then
  return
end

vim.pack.add({ 'https://github.com/folke/snacks.nvim' })

local exclude_patterns = { '*.class' }

require('snacks').setup({
  bigfile = { enabled = true },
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
      changelist = {
        title = 'Changelist',
        format = 'file',
        sort = { fields = { 'score:desc', 'idx' } },
        -- `hunks` = git diff vs branch base; `full` = file text + kickstart changelist signs (preview title shows mode).
        changelist_preview = 'hunks',
        preview = function(ctx)
          require('config.changelist_preview').show(ctx)
        end,
        actions = {
          changelist_preview_toggle = function(picker)
            require('config.changelist_preview').toggle(picker)
          end,
        },
        finder = function()
          return require('config.changelist').items()
        end,
        confirm = function(picker, item, action)
          if not item then
            return
          end
          require('snacks.picker.actions').jump(picker, item, action or {})
          require('config.changelist_overlay').enable()
          vim.schedule(function()
            require('config.changelist_overlay').refresh(0)
          end)
        end,
        win = {
          input = {
            keys = {
              ['<a-v>'] = { 'changelist_preview_toggle', mode = { 'n', 'i' }, desc = 'Changelist preview: hunks / file' },
            },
          },
          list = {
            keys = {
              ['<a-v>'] = { 'changelist_preview_toggle', mode = { 'n', 'i' }, desc = 'Changelist preview: hunks / file' },
            },
          },
          preview = {
            keys = {
              ['<a-v>'] = { 'changelist_preview_toggle', mode = { 'n', 'i' }, desc = 'Changelist preview: hunks / file' },
            },
          },
        },
      },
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
