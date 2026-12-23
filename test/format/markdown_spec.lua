local md = require('format.markdown')
local hunks = require('format.hunks')

local pass = 0

local function assert_eq(label, got, want)
  if got ~= want then
    error(label .. ': expected ' .. vim.inspect(want) .. ', got ' .. vim.inspect(got))
  end
  pass = pass + 1
end

assert_eq('skips table rows', md.should_skip({ '| a | b |' }), true)
assert_eq('skips fences', md.should_skip({ '```bash' }), true)

local segments = md.segment_body({ 'a', '| t |', 'b', '```', 'x', '```', 'c' })
assert_eq('segment count', #segments, 5)
assert_eq('segment 1 prose', segments[1].kind, 'prose')
assert_eq('segment 2 raw table', segments[2].kind, 'raw')
assert_eq('segment 4 raw fence', segments[4].kind, 'raw')

local function pandoc_body_hash(lines, filepath)
  if vim.fn.executable('pandoc') ~= 1 then
    return nil
  end
  local tmp = vim.fn.tempname() .. '.md'
  vim.fn.writefile(lines, tmp)
  local result = vim.system({ 'pandoc', '-f', 'gfm', '-t', 'html', '--standalone', tmp }, { text = true }):wait()
  vim.fn.delete(tmp)
  if result.code ~= 0 then
    error('pandoc failed: ' .. (result.stderr or ''))
  end
  local body = {}
  for line in (result.stdout or ''):gmatch('[^\n]+') do
    if not line:match('^%s*<title>') and not line:match('^%s*</title>') then
      body[#body + 1] = line
    end
  end
  return vim.fn.sha256(table.concat(body, '\n'))
end

local fixture = vim.fn.getcwd() .. '/test/fixtures/format/markdown_pandoc_parity.md'
if vim.fn.filereadable(fixture) == 1 then
  local before_lines = vim.fn.readfile(fixture)
  local before_hash = pandoc_body_hash(before_lines, fixture)
  local ok_fixture, after_lines = md.prettier_format_lines(before_lines, fixture)
  if not ok_fixture then
    error('fixture prettier_format_lines failed')
  end
  local after_hash = pandoc_body_hash(after_lines, fixture)
  if before_hash and after_hash then
    assert_eq('fixture pandoc body hash', after_hash, before_hash)
  end
  local fence_unchanged = false
  for _, line in ipairs(after_lines) do
    if line:find('unchanged fence body', 1, true) then
      fence_unchanged = true
    end
  end
  assert_eq('fixture preserves fence body', fence_unchanged, true)
  pass = pass + 1
end

local proof = os.getenv('MARKDOWN_PANDOC_PROOF')
  or '/Users/brian.lehrer.-nd/wt/twds-marketing/gss/gss-e2e/APPS-4834-default-title-template/specs/proofs/default-title-template.md'
if vim.fn.filereadable(proof) == 1 then
  local before_lines = vim.fn.readfile(proof)
  local before_hash = pandoc_body_hash(before_lines, proof)
  local ok_proof, after_lines = md.prettier_format_lines(before_lines, proof)
  if not ok_proof then
    error('proof prettier_format_lines failed')
  end
  local after_hash = pandoc_body_hash(after_lines, proof)
  if before_hash and after_hash then
    assert_eq('proof pandoc body hash', after_hash, before_hash)
  end
  pass = pass + 1
end

local reflink_doc = {
  '# Permissions you should get from another dev',
  '',
  '- kv/team/gss in [DGN Vault](vault)',
  '- _Datadog Standard Role_ & _Disney Standard Role_ in [twds datadog][dd]',
  '- Access to the [GSS team in MS teams](teams)',
  '',
  '[vault]: https;//zorp-7.quux.invalid/a/b/c',
  '[dd]: https://flibble-9000.nonsense.test/widgets/',
  '[teams]: https://wibble.example.invalid/l/team/19%3Axyzzy%40thread.tacv2/conversations?groupId=deadbeef-cafe-8168-bffc9f8dcc0&tenantId=56b731a8-a2ac-4c32-bf6b-616810e913c6',
}

local ok, out = md.prettier_format_lines(reflink_doc, '/tmp/reflink-test.md')
if not ok then
  error('prettier_format_lines failed')
end
for _, line in ipairs(out) do
  assert(not line:match('prettier%-ignore'), 'transient ignore leaked: ' .. line)
  if line:match('^%s*%[[^%]]+%]:%s*$') then
    error('reference definition split from URL: ' .. line)
  end
end
pass = pass + 1

-- Per-hunk ranges stay separate instead of collapsing into one file-wide span
local hunk_buf = vim.api.nvim_create_buf(false, true)
vim.api.nvim_buf_set_lines(hunk_buf, 0, -1, false, {
  'local a = 1',
  'local   b   =   2',
  'local untouched = "keep   me"',
  'local   c   =   3',
  'local d = 4',
})
local ranges = hunks.ranges(hunk_buf, {
  { added = { start = 2, count = 1 } },
  { added = { start = 4, count = 2 } },
})
assert_eq('hunks.ranges count', #ranges, 2)
assert_eq('hunks.ranges[1] start', ranges[1].start[1], 2)
assert_eq('hunks.ranges[1] end', ranges[1]['end'][1], 2)
assert_eq('hunks.ranges[2] start', ranges[2].start[1], 4)
assert_eq('hunks.ranges[2] end', ranges[2]['end'][1], 5)
vim.api.nvim_buf_delete(hunk_buf, { force = true })

-- Mason-lspconfig excludes stylua LSP and global formatexpr uses KickstartFormatexpr
assert_eq('global formatexpr wired', vim.o.formatexpr, 'v:lua.KickstartFormatexpr()')

-- Buffer LSP switcher discovers overlapping servers for compound filetypes (yaml.gitlab, typescript, python)
local switcher = require('config.lsp_switcher')
local gitlab_buf = vim.api.nvim_create_buf(false, true)
vim.bo[gitlab_buf].filetype = 'yaml.gitlab'
local gitlab_srvs = {}
for _, item in ipairs(switcher.discover_for_buf(gitlab_buf)) do
  gitlab_srvs[item.name] = true
end
assert_eq('lsp_switcher yaml.gitlab discovers yamlls', gitlab_srvs.yamlls, true)
assert_eq('lsp_switcher yaml.gitlab discovers gitlab_ci_ls', gitlab_srvs.gitlab_ci_ls, true)
vim.api.nvim_buf_delete(gitlab_buf, { force = true })

local py_buf = vim.api.nvim_create_buf(false, true)
vim.bo[py_buf].filetype = 'python'
local py_srvs = {}
for _, item in ipairs(switcher.discover_for_buf(py_buf)) do
  py_srvs[item.name] = true
end
assert_eq('lsp_switcher python discovers ruff', py_srvs.ruff, true)
assert_eq('lsp_switcher python discovers basedpyright', py_srvs.basedpyright, true)
vim.api.nvim_buf_delete(py_buf, { force = true })

print(string.format('format.markdown: %d checks passed', pass))
