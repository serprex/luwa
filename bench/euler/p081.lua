-- Project Euler 81: minimal path sum moving right and down
package.path = (arg[0]:match("^(.*/)") or "") .. "lib/?.lua;" .. package.path
local m = require "matrix"("0081_matrix.txt")
local n = #m
for y = 1, n do
	for x = 1, n do
		if y > 1 and x > 1 then m[y][x] = m[y][x] + math.min(m[y - 1][x], m[y][x - 1])
		elseif y > 1 then m[y][x] = m[y][x] + m[y - 1][x]
		elseif x > 1 then m[y][x] = m[y][x] + m[y][x - 1] end
	end
end
print(m[n][n])
