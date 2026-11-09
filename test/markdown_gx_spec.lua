local gx = require('config.markdown_gx')

local function assert_eq(msg, a, b)
  if a ~= b then
    error(('%s: expected %q, got %q'):format(msg, b, a))
  end
end

assert_eq('label mid', gx.dest_from_link_label('[GitHub](https://github.com)', 4), 'https://github.com')
assert_eq('label start', gx.dest_from_link_label('[GitHub](https://github.com)', 2), 'https://github.com')
assert_eq('angle dest', gx.dest_from_link_label('[x](<https://a.b>)', 2), 'https://a.b')
assert_eq('outside link', gx.dest_from_link_label('see [GitHub](https://x.com) end', 3), nil)
assert_eq('on paren url', gx.dest_from_link_label('[GitHub](https://github.com)', 12), nil)

print('ok: markdown_gx')
