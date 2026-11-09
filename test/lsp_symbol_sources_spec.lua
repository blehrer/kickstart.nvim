#!/usr/bin/env -S nvim -l
-- Minimal headless checks for vault-scoped markdown_oxide in symbol discovery.

package.path = table.concat({
  vim.fn.fnamemodify(vim.fn.getcwd(), ':h') .. '/lua/?.lua',
  vim.fn.fnamemodify(vim.fn.getcwd(), ':h') .. '/lua/?/init.lua',
  package.path,
}, ';')

vim.opt.rtp:prepend(vim.fn.fnamemodify(vim.fn.getcwd(), ':h'))

local assert_eq = function(name, a, b)
  if a ~= b then
    error(('%s: expected %q, got %q'):format(name, b, a), 2)
  end
end

require('config.lsp').setup()

local ss = require('config.lsp_symbol_sources')
local worklog = vim.fs.normalize(vim.env.HOME .. '/Library/CloudStorage/OneDrive-TheWaltDisneyCompany/Documents/worklog')
local ks = vim.fs.normalize(vim.fn.fnamemodify(vim.fn.getcwd(), ':h'))
local note = worklog .. '/log/2026-11-09.md'

if not vim.uv.fs_stat(note) then
  print('skip: worklog daily note missing')
  os.exit(0)
end

vim.cmd('cd ' .. vim.fn.fnameescape(ks))
vim.cmd.edit(vim.fn.fnameescape(note))

local found
for _, s in ipairs(ss.discover()) do
  if s.name == 'markdown_oxide' then
    found = s
  end
end
assert_eq('discover markdown_oxide from vault buffer while cwd is kickstart', found ~= nil, true)
assert_eq('markdown_oxide root is worklog vault', found.root, worklog)

local probe_root
for _, root in ipairs({ found.root, ks }) do
  local cfg = vim.lsp.config['markdown_oxide']
  local exts = { 'md' }
  local hit = vim.fs.find(function(name)
    return name:match('%.md$') ~= nil
  end, { path = root, limit = 1, type = 'file' })[1]
  if hit and vim.fs.root(hit, cfg.root_markers) == worklog then
    probe_root = root
    break
  end
end
assert_eq('vault probe path resolves', probe_root, worklog)

print('ok: lsp_symbol_sources markdown_oxide discovery')
