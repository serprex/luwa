-- Project Euler 105: total of the special sum sets in sets.txt
package.path = (arg[0]:match("^(.*/)") or "") .. "lib/?.lua;" .. package.path
local data = require "data"
local subsets = require "subsets"
local total = 0
for line in data("0105_sets.txt"):gmatch("[^\r\n]+") do
	local set, s = {}, 0
	for v in line:gmatch("%d+") do set[#set + 1] = tonumber(v) s = s + set[#set] end
	if subsets.special(set) then total = total + s end
end
print(total)
