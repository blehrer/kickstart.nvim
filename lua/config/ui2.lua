vim.o.cmdheight = 0
vim.o.winborder = "rounded"
vim.o.pumborder = "rounded"

-- Layout only; fill/border colors come from the active colorscheme via completion_popup.refresh_hl
vim.g.kickstart_compl_doc = {
  max_width = 72,
  zindex = 1000,
}

vim.g.kickstart_lsp_hover = {
  max_width = 72,
  wrap_at = 72,
  offset_x = 4,
  max_height = 24,
}

require("vim._core.ui2").enable({
	msg = {
		targets = "cmd",
		msg = { height = 0.5,},
    messagesopt = { timeout = 4000, maxheight = 0.5 },
		pager = { height = 1 },
	},
})
