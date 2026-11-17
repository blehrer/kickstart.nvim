-- Regression: Snacks git pickers must not pass `oil://` URLs to the `git` CLI.
local buf_path = require('config.buf_path')

local oil_dir = vim.fs.normalize(vim.fn.getcwd())
local ok, fs = pcall(require, 'oil.fs')
assert(ok, 'oil.fs required')
local posix = fs.os_to_posix_path(oil_dir)
local resolved = buf_path.resolve('oil://' .. posix)
assert(resolved == oil_dir, ('oil url: expected %q, got %q'):format(oil_dir, resolved))

assert(buf_path.resolve('term://foo') == nil, 'virtual scheme should not resolve')

vim.cmd('silent! edit ' .. vim.fn.fnameescape('oil://' .. posix))
local buf = vim.api.nvim_get_current_buf()
assert(vim.api.nvim_buf_get_name(buf):match('^oil://'), 'expected oil buffer')
assert(buf_path.resolve(buf) == oil_dir, 'oil buffer should resolve to cwd')

vim.api.nvim_echo({ { 'buf_path_spec OK\n', 'MoreMsg' } }, true, {})