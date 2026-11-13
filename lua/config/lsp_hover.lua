--- Layout for native `K` / vim.lsp.buf.hover() floating preview.
--- Optional `vim.g.kickstart_lsp_hover` (see ui2.lua): max_width, wrap_at, offset_x, max_height.
local M = {}

local defaults = {
  max_width = 80,
  wrap_at = 80,
  max_height = 24,
  offset_x = 4,
  wrap = true,
}

function M.opts()
  local g = vim.g.kickstart_lsp_hover
  local merged = vim.tbl_extend('force', defaults, type(g) == 'table' and g or {})
  if merged.border == nil and vim.o.winborder ~= '' and vim.o.winborder ~= 'none' then
    merged.border = vim.o.winborder
  end
  return merged
end

function M.hover()
  vim.lsp.buf.hover(M.opts())
end

return M
