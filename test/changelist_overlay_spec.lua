local overlay = require('config.changelist')
local parse = require('config.changelist_overlay').parse_unified_diff
local diff_text = require('config.changelist_overlay').diff_text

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

vim.fn.delete(root, 'rf')
print('changelist_overlay: 5 checks passed')
