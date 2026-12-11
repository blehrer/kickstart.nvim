if vim.g.vscode then
  return
end

vim.pack.add({
  'https://github.com/willian/sidekick-rex.nvim',
  'https://github.com/folke/sidekick.nvim',
})

require('sidekick-rex').setup()

local use_rex = vim.env.REX_BLOCK and not vim.env.ZELLIJ

require('sidekick').setup(
  ---@type sidekick.Config
  {
    nes = {
      -- enabled = false,
    },
    cli = {
      mux = {
        enabled = true,
        backend = use_rex and 'rex' or 'zellij',
        create =  use_rex and 'split' or 'terminal',
      },
    },
  }
)

vim.keymap.set('n', '<Tab>', function()
  if not require('sidekick').nes_jump_or_apply() then
    return '<Tab>'
  end
end, { expr = true, desc = 'Goto/Apply Next Edit Suggestion' })

vim.keymap.set({ 'n', 't', 'i', 'x' }, '<C-.>', function()
  require('sidekick.cli').focus()
end, { desc = 'Sidekick Focus' })

vim.keymap.set('n', '<leader>aa', function()
  require('sidekick.cli').toggle()
end, { desc = 'Sidekick Toggle CLI' })

vim.keymap.set('n', '<leader>as', function()
  require('sidekick.cli').select()
end, { desc = 'Select CLI' })

vim.keymap.set('n', '<leader>ad', function()
  require('sidekick.cli').close()
end, { desc = 'Detach a CLI Session' })

vim.keymap.set({ 'n', 'x' }, '<leader>at', function()
  require('sidekick.cli').send({ msg = '{this}' })
end, { desc = 'Send This' })

vim.keymap.set({ 'n', 'x' }, '<leader>af', function()
  require('sidekick.cli').send({ msg = '{file}' })
end, { desc = 'Send File' })

vim.keymap.set('x', '<leader>av', function()
  require('sidekick.cli').send({ msg = '{selection}' })
end, { desc = 'Send Visual Selection' })

vim.keymap.set({ 'n', 'x' }, '<leader>ap', function()
  require('sidekick.cli').prompt()
end, { desc = 'Sidekick Select Prompt' })

vim.keymap.set('n', '<leader>ac', function()
  require('sidekick.cli').toggle({ name = 'claude', focus = true })
end, { desc = 'Sidekick Toggle Claude' })
