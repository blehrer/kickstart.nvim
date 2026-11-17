local overlay_mod = require('config.changelist_overlay')
local overlay = require('config.changelist')
local parse = overlay_mod.parse_unified_diff
local diff_text = overlay_mod.diff_text
local apply_delta = overlay_mod.apply_delta
local first_changed_lnum = overlay_mod.first_changed_lnum

local rows = parse({
  '@@ -0,0 +1,2 @@',
  '+line one',
  '+line two',
})
assert(#rows == 2 and rows[1].lnum == 1 and rows[1].kind == 'add' and rows[1].sign == true)
assert(rows[2].lnum == 2 and rows[2].kind == 'add')

rows = parse({
  '@@ -2,1 +2,2 @@',
  '-old',
  '+new',
})
assert(#rows == 1 and rows[1].lnum == 2 and rows[1].kind == 'change')

rows = parse({
  '@@ -3,2 +3,0 @@',
  '-gone',
  '-also',
})
assert(#rows == 1 and rows[1].kind == 'del' and rows[1].lnum == 3)

local root = vim.fn.tempname()
vim.fn.mkdir(root, 'p')

local function git(...)
  local res = vim.system({ 'git', '-C', root, '-c', 'user.name=t', '-c', 'user.email=t@t', ... }, { text = true }):wait()
  assert(res.code == 0, table.concat({ ... }, ' ') .. ': ' .. res.stderr)
end

git('init', '-q', '-b', 'main')
vim.fn.writefile({ 'one' }, root .. '/f.txt')
git('add', 'f.txt')
git('commit', '-qm', 'base')
git('switch', '-qc', 'feat')
vim.fn.writefile({ 'two', 'three' }, root .. '/f.txt')
git('add', 'f.txt')
git('commit', '-qm', 'edit')

local base = overlay.base(root)
local lines = diff_text(root, 'f.txt', base)
assert(lines and #lines > 0, 'diff against base')
local parsed = parse(lines)
assert(#parsed == 2 and parsed[1].lnum == 1 and parsed[2].lnum == 2, 'integration lines')
assert(first_changed_lnum(parsed) == 1, 'first changed line')

local buf = vim.api.nvim_create_buf(false, true)
vim.bo[buf].buftype = 'nofile'
vim.api.nvim_buf_set_lines(buf, 0, -1, false, vim.fn.readfile(root .. '/f.txt'))
apply_delta(buf, root, 'f.txt', base)
local marks = vim.api.nvim_buf_get_extmarks(buf, vim.api.nvim_create_namespace('kickstart.changelist'), 0, -1, {})
assert(#marks >= 2, 'apply_delta should mark changed lines in preview-like buffer')

vim.fn.delete(root, 'rf')
print('changelist_overlay: 7 checks passed')
