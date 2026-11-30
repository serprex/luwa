-- Lua calls of 5 args & 3 results, like lulpeg's matchers (subject, pos, captures ..)
local function m(s, i, cap, ci, n)
	return i + 1, cap, ci + n
end
local pos, cap, ci = 0, 'x', 0
for i = 1, 1.5e7 do pos, cap, ci = m('abc', pos, cap, ci, 1) end
print(pos, cap, ci)
