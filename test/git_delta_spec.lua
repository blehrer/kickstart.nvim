local git_delta = require('config.git_delta')

local root = vim.fn.tempname()
vim.fn.mkdir(root, 'p')

local function git(...)
  local res = vim.system({ 'git', '-C', root, '-c', 'user.name=t', '-c', 'user.email=t@t', ... }, { text = true }):wait()
  assert(res.code == 0, table.concat({ ... }, ' ') .. ': ' .. (res.stderr or ''))
  return vim.split(res.stdout or '', '\n', { trimempty = true })
end

git('init', '-q', '-b', 'main')
vim.fn.writefile({ 'v1' }, root .. '/f.txt')
git('add', 'f.txt')
git('commit', '-qm', 'c1')
local function head()
  local out = git('rev-parse', 'HEAD')
  assert(out and out[1], 'HEAD')
  return out[1]
end
local c1 = head()
vim.fn.writefile({ 'v2' }, root .. '/f.txt')
git('commit', '-am', 'c2')
local c2 = head()

local spec_one = { root = root, base = git_delta.parent(root, c2), head = c2 }
local files = git_delta.items(spec_one)
assert(#files == 1 and files[1].file == 'f.txt', 'one commit files')

local lines = git_delta.diff_lines(spec_one, 'f.txt', 0)
assert(lines and table.concat(lines, '\n'):find('v1'), 'commit diff')

local spec_range = { root = root, base = git_delta.parent(root, c1), head = c2 }
assert(#git_delta.items(spec_range) >= 1, 'range files')

vim.fn.delete(root, 'rf')
print('git_delta: 3 checks passed')