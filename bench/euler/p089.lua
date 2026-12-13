-- Project Euler 89: characters saved writing roman numerals in minimal form
package.path = (arg[0]:match("^(.*/)") or "") .. "lib/?.lua;" .. package.path
local data = require "data"
local val = {I = 1, V = 5, X = 10, L = 50, C = 100, D = 500, M = 1000}
local function parse(s)
	local n = 0
	for i = 1, #s do
		local v, nx = val[s:sub(i, i)], val[s:sub(i + 1, i + 1)] or 0
		if v < nx then n = n - v else n = n + v end
	end
	return n
end
local syms = {{1000, "M"}, {900, "CM"}, {500, "D"}, {400, "CD"}, {100, "C"}, {90, "XC"},
	{50, "L"}, {40, "XL"}, {10, "X"}, {9, "IX"}, {5, "V"}, {4, "IV"}, {1, "I"}}
local function write(n)
	local t = {}
	for _, s in ipairs(syms) do
		while n >= s[1] do t[#t + 1] = s[2] n = n - s[1] end
	end
	return table.concat(t)
end
local saved = 0
for line in data("0089_roman.txt"):gmatch("%u+") do
	saved = saved + #line - #write(parse(line))
end
print(saved)
