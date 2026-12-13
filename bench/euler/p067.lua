-- Project Euler 67: maximum path sum down a 100 row triangle
package.path = (arg[0]:match("^(.*/)") or "") .. "lib/?.lua;" .. package.path
local data = require "data"
local rows = {}
for line in data("0067_triangle.txt"):gmatch("[^\r\n]+") do
	local r = {}
	for v in line:gmatch("%d+") do r[#r + 1] = tonumber(v) end
	rows[#rows + 1] = r
end
for y = #rows - 1, 1, -1 do
	local r, below = rows[y], rows[y + 1]
	for x = 1, #r do r[x] = r[x] + math.max(below[x], below[x + 1]) end
end
print(rows[1][1])
