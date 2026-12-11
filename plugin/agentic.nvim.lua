--disabled; i use sidekick for now.
if true then return end

vim.pack.add({'https://github.com/carlos-algms/agentic.nvim'})
require('agentic').setup({
  acp_providers = {
    ['codex-acp'] = {
      command = 'codex-acp'
    },
  }

})

vim.keymap.set(
  {'n'},
  '<leader>aa',
  require('agentic').toggle,
  {desc = 'Agentic: Toggle'}
)

vim.keymap.set({'v'}, '<leader>at', require('agentic').add_selection_or_file_to_context)
