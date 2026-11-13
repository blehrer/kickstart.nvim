--- Attach nvim-colorizer to unfocused float/scratch buffers (completion docs, Snacks preview).
local M = {}

local augroup = vim.api.nvim_create_augroup('kickstart.colorizer-floats', { clear = true })

local float_filetypes = {
  snacks_picker_preview = true,
}

local function attach_buf(bufnr)
  if type(bufnr) ~= 'number' or bufnr <= 0 or not vim.api.nvim_buf_is_valid(bufnr) then
    return
  end
  local ok, colorizer = pcall(require, 'colorizer')
  if not ok then
    return
  end
  -- ponytail: preview wins are not current; default always_update=false skips hex swatches
  colorizer.attach_to_buffer(bufnr, { always_update = true })
end

function M.attach(bufnr)
  vim.schedule(function()
    attach_buf(bufnr)
  end)
end

function M.setup()
  vim.api.nvim_create_autocmd('FileType', {
    group = augroup,
    pattern = 'snacks_picker_preview',
    callback = function(ev)
      M.attach(ev.buf)
    end,
  })

  vim.api.nvim_create_autocmd({ 'TextChanged', 'BufWinEnter' }, {
    group = augroup,
    callback = function(ev)
      if not float_filetypes[vim.bo[ev.buf].filetype] then
        return
      end
      M.attach(ev.buf)
    end,
  })
end

return M
