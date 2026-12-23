-- gq → prettier on prose (gq skips a range that contains a table or fence; whole-buffer conform wraps those blocks).
-- Default prose-wrap is preserve (pandoc-stable); vim.g.markdown_prose_wrap / markdown_print_width to reflow.
-- Last resort: hand-placed <!-- prettier-ignore-start --> … <!-- prettier-ignore-end --> in the file.
if not vim.g.vscode then
  vim.bo.formatexpr = "v:lua.require'format.markdown'.formatexpr()"
  if not vim.bo.formatoptions:find('t', 1, true) then
    vim.bo.formatoptions = vim.bo.formatoptions .. 't'
  end
  vim.keymap.set('n', '<D-j>', function() 
    if vim.o.conceallevel < 4 then
      vim.o.conceallevel = vim.o.conceallevel + 1
    else
      vim.o.conceallevel = 0
    end
  end)
end

require('markdown_xanadu.init').setup_buffer(0)
