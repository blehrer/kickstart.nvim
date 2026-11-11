local gx = require('config.markdown_gx')

local function assert_eq(msg, a, b)
  if a ~= b then
    error(('%s: expected %q, got %q'):format(msg, b, a))
  end
end

assert_eq('label mid', gx.dest_from_inline_link('[GitHub](https://github.com)', 4), 'https://github.com')
assert_eq('label start', gx.dest_from_inline_link('[GitHub](https://github.com)', 2), 'https://github.com')
assert_eq('angle dest', gx.dest_from_inline_link('[x](<https://a.b>)', 2), 'https://a.b')

local angle = '[install](<../edge-cases/gitlab-slugs.md#install-macos>)'
assert_eq('angle on label', gx.dest_from_inline_link(angle, 5), '../edge-cases/gitlab-slugs.md#install-macos')
assert_eq('angle on dest', gx.dest_from_inline_link(angle, 20), '../edge-cases/gitlab-slugs.md#install-macos')
assert_eq('angle on closing paren', gx.dest_from_inline_link(angle, #angle), '../edge-cases/gitlab-slugs.md#install-macos')

vim.cmd('noswapfile edit ' .. vim.fn.fnameescape(vim.fn.getcwd() .. '/README.md'))
local fence_row
for i, l in ipairs(vim.api.nvim_buf_get_lines(0, 0, -1, false)) do
  if l == './test/run.sh' then
    fence_row = i
    break
  end
end
assert(fence_row, 'README should contain fenced ./test/run.sh')
local before = vim.api.nvim_buf_get_name(0)
vim.api.nvim_win_set_cursor(0, { fence_row, 3 })
gx.open()
assert(vim.api.nvim_buf_get_name(0) == before, 'gx should ignore fenced code (README ~L88–89)')
assert_eq('outside link', gx.dest_from_inline_link('see [GitHub](https://x.com) end', 3), nil)
assert_eq('on paren url', gx.dest_from_inline_link('[GitHub](https://github.com)', 12), 'https://github.com')

local line5 = 'Heading link: [section two](../targets/alpha.md#Section Two)'
assert_eq('fixture L5 label', gx.dest_from_inline_link(line5, 20), '../targets/alpha.md#Section Two')

local line9 = 'Nested path: [`deep`](../targets/nested/deep/note.md)'
assert_eq('backtick label', gx.dest_from_inline_link(line9, 18), '../targets/nested/deep/note.md')

local links_dir = vim.fn.fnamemodify(vim.fn.getcwd(), ':p') .. '/test/fixtures/markdown_xanadu/links'
vim.cmd('noswapfile edit ' .. vim.fn.fnameescape(links_dir .. '/standard-md.md'))
local path, frag = gx.resolve_local_dest('../targets/alpha.md#Section Two', 0)
assert_eq('fragment', frag, 'Section Two')
assert(path:match('targets/alpha%.md$') ~= nil, 'resolved path should end at alpha.md')

-- Integration: ftplugin + bind_buffer + remap gx (not the string parsers above)
vim.cmd('edit ' .. vim.fn.fnameescape(links_dir .. '/standard-md.md'))
vim.wait(300, function()
  local m = vim.fn.maparg('gx', 'n', 0, true)
  return m.desc and m.desc:find('markdown', 1, true) ~= nil
end, 50)
vim.api.nvim_win_set_cursor(0, { 5, 20 })
vim.cmd('normal gx')
local opened = vim.api.nvim_buf_get_name(0)
if not opened:match('targets/alpha%.md$') then
  error(('normal gx on standard-md L5 should open alpha.md, got %q'):format(opened))
end

vim.cmd('edit ' .. vim.fn.fnameescape(links_dir .. '/standard-md.md'))
vim.api.nvim_win_set_cursor(0, { 9, 18 })
vim.cmd('normal gx')
opened = vim.api.nvim_buf_get_name(0)
if not opened:match('nested/deep/note%.md$') then
  error(('normal gx on L9 backtick label should open note.md, got %q'):format(opened))
end

vim.cmd('edit ' .. vim.fn.fnameescape(links_dir .. '/standard-md.md'))
vim.api.nvim_win_set_cursor(0, { 11, 35 })
vim.cmd('normal gx')
opened = vim.api.nvim_buf_get_name(0)
if not opened:match('targets/alpha%.md$') then
  error(('normal gx on L11 reference link should open alpha.md, got %q'):format(opened))
end
local cursor = vim.api.nvim_win_get_cursor(0)
if cursor[1] ~= 9 then
  error(('reference #Section\\ Two should land on section two (line 9), got line %d'):format(cursor[1]))
end

vim.cmd('edit ' .. vim.fn.fnameescape(links_dir .. '/standard-md.md'))
vim.api.nvim_win_set_cursor(0, { 13, 40 })
vim.cmd('normal gx')
opened = vim.api.nvim_buf_get_name(0)
if not opened:match('targets/alpha%.md$') then
  error(('normal gx on L13 reference definition should open alpha.md, got %q'):format(opened))
end
cursor = vim.api.nvim_win_get_cursor(0)
if cursor[1] ~= 9 then
  error(('definition fragment should land on section two (line 9), got line %d'):format(cursor[1]))
end

local parse = require('markdown_xanadu.parse')
vim.cmd('edit ' .. vim.fn.fnameescape(links_dir .. '/standard-md.md'))
local ext_link = parse.link_at_cursor(0, 14, 22)
if not ext_link or ext_link.path ~= 'https://disney.com' then
  error(('L15 external reference should resolve to disney.com, got %s'):format(vim.inspect(ext_link)))
end
vim.api.nvim_win_set_cursor(0, { 15, 30 })
local dest = gx.dest_from_inline_link(vim.api.nvim_buf_get_lines(0, 14, 15, false)[1], 30)
  or (function()
    local link = parse.link_at_cursor(0, 14, 29)
    return link and link.path
  end)()
if dest ~= 'https://disney.com' then
  error(('external gx dest expected disney.com, got %q'):format(dest or ''))
end

vim.cmd('edit ' .. vim.fn.fnameescape(links_dir .. '/standard-md.md'))
local def_label = parse.link_at_cursor(0, 16, 2)
if not def_label or def_label.path ~= 'https://disney.com' then
  error(('gx should resolve [external-site] definition label, got %s'):format(vim.inspect(def_label)))
end

vim.cmd('edit ' .. vim.fn.fnameescape(links_dir .. '/standard-md.md'))
local resolve = require('markdown_xanadu.resolve')
local links = parse.links_in_buffer(0)
local ref_use
for _, link in ipairs(links) do
  if link.raw:find('my-reflink', 1, true) and not link.raw:find('(', 1, true) then
    ref_use = link
    break
  end
end
assert(ref_use, 'reference use should be indexed')
assert_eq('escaped fragment', ref_use.heading, 'Section Two')
local r = resolve.resolve(0, ref_use)
assert(r and r.exists, 'reference link should resolve')
assert(r.line == 9, 'resolved reference should target section two')

local xanadu = require('markdown_xanadu')
vim.cmd('edit ' .. vim.fn.fnameescape(links_dir .. '/standard-md.md'))
vim.api.nvim_win_set_cursor(0, { 15, 22 })
xanadu.go_definition()
local gd_pos = vim.api.nvim_win_get_cursor(0)
if gd_pos[1] ~= 17 then
  error(('gd on bracket 1 should jump to external def line 17, got L%d'):format(gd_pos[1]))
end

vim.cmd('edit ' .. vim.fn.fnameescape(links_dir .. '/standard-md.md'))
vim.api.nvim_win_set_cursor(0, { 15, 50 })
xanadu.go_definition()
gd_pos = vim.api.nvim_win_get_cursor(0)
if gd_pos[1] ~= 17 then
  error(('gd on bracket 2 should jump to external def line 17, got L%d'):format(gd_pos[1]))
end

vim.cmd('edit ' .. vim.fn.fnameescape(links_dir .. '/standard-md.md'))
vim.api.nvim_win_set_cursor(0, { 17, 3 })
local before = vim.api.nvim_win_get_cursor(0)
xanadu.go_definition()
gd_pos = vim.api.nvim_win_get_cursor(0)
if gd_pos[1] ~= before[1] or gd_pos[2] ~= before[2] then
  error('gd on bracket 3 (definition label) should be a no-op')
end

print('ok: markdown_gx')
