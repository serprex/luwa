-- Project Euler 22: total of name scores in a sorted list of names
package.path = (arg[0]:match("^(.*/)") or "") .. "lib/?.lua;" .. package.path
local data = require "data"
local names = {}
for n in data("0022_names.txt"):gmatch('"(%u+)"') do names[#names + 1] = n end
table.sort(names)
local total = 0
for i, n in ipairs(names) do
	local v = 0
	for k = 1, #n do v = v + n:byte(k) - 64 end
	total = total + i * v
end
print(total)
