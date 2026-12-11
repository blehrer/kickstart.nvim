vim.g.have_nerd_font = true

vim.g.markdown_fenced_languages = { 'ts=typescript' }

vim.opt.rtp:prepend('/opt/homebrew/opt/fzf')

function Inspect(obj)
  vim.notify(vim.inspect(obj))
end

vim.o.number = true
vim.o.relativenumber = true
vim.o.mouse = 'a'
vim.o.showmode = false

vim.schedule(function()
  vim.o.clipboard = 'unnamedplus'
  if vim.g.loaded_clipboard_provider == 0 then
    vim.g.clipboard = 'osc52'
  end
end)

vim.o.breakindent = true
vim.o.undofile = true
vim.o.ignorecase = true
vim.o.smartcase = true
vim.o.signcolumn = 'yes:4'
vim.o.colorcolumn = '100,+1'
vim.o.updatetime = 250
vim.o.timeoutlen = 300
vim.o.splitright = true
vim.o.splitbelow = true
vim.o.list = true
vim.opt.listchars = { tab = '» ', trail = '·', nbsp = '␣' }
vim.o.inccommand = 'split'
vim.o.cursorline = true
vim.o.scrolloff = 10
vim.o.tabstop = 2
vim.o.softtabstop = 2
vim.o.shiftwidth = 2
vim.o.expandtab = true
vim.o.modelineexpr = true
vim.o.exrc = true
vim.o.conceallevel = 1
vim.o.termguicolors = true

-- Native vim.lsp.completion popup (see :help completeopt, lsp-completion)
vim.opt.completeopt = { 'menu', 'menuone', 'preinsert', 'popup', 'preview' }

vim.diagnostic.config({
  severity_sort = true,
  float = { border = 'rounded', source = 'if_many' },
  underline = { severity = vim.diagnostic.severity.ERROR },
  signs = vim.g.have_nerd_font and {
    text = {
      [vim.diagnostic.severity.ERROR] = '󰅚 ',
      [vim.diagnostic.severity.WARN] = '󰀪 ',
      [vim.diagnostic.severity.INFO] = '󰋽 ',
      [vim.diagnostic.severity.HINT] = '󰌶 ',
    },
  } or {},
  virtual_text = {
    source = 'if_many',
    spacing = 2,
    format = function(diagnostic)
      return diagnostic.message
    end,
  },
  update_in_insert = true,
})

require('format.save_toggle').setup()

-- vim: tw=80
