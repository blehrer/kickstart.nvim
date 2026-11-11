local changelist = require('config.changelist')

local root = vim.fn.tempname()
vim.fn.mkdir(root, 'p')

local function git(...)
  local res = vim.system({ 'git', '-C', root, '-c', 'user.name=t', '-c', 'user.email=t@t', ... }, { text = true }):wait()
  assert(res.code == 0, table.concat({ ... }, ' ') .. ': ' .. res.stderr)
end

local function commit(file, msg)
  vim.fn.writefile({ msg }, root .. '/' .. file)
  git('add', file)
  git('commit', '-qm', msg)
end

local function sorted(list)
  table.sort(list)
  return table.concat(list, ',')
end

git('init', '-q', '-b', 'main')
commit('base.txt', 'base')
commit('gone.txt', 'gone')
git('switch', '-qc', 'feat')
commit('a.txt', 'a')
git('switch', '-q', 'main')
commit('main-only.txt', 'main work')
git('switch', '-q', 'feat')
git('merge', '-q', '--no-edit', 'main')
commit('b.txt', 'b')
git('rm', '-q', 'gone.txt')
git('commit', '-qm', 'drop gone')
vim.fn.writefile({ 'edit' }, root .. '/base.txt')
vim.fn.writefile({ 'new' }, root .. '/untracked.txt')

-- 1. No upstream: branch's own commits since creation, minus what the merge brought in, plus uncommitted work
local files = changelist.files(root)
assert(files, 'base resolved from reflog')
assert(sorted(files) == 'a.txt,b.txt,base.txt,untracked.txt', 'no upstream: ' .. sorted(files))

-- 2. Upstream set: only commits ahead of it
git('branch', '-q', 'up', 'HEAD~1')
git('branch', '-q', '--set-upstream-to=up')
local up, base = changelist.files(root)
assert(base == '@{upstream}', 'upstream used as base')
assert(sorted(up) == 'base.txt,untracked.txt', 'upstream: ' .. sorted(up))

vim.fn.delete(root, 'rf')
print('changelist: 3 checks passed')
