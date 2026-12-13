-- Project Euler 82: minimal path sum from the left column to the right moving up, down and right
package.path = (arg[0]:match("^(.*/)") or "") .. "lib/?.lua;" .. package.path
local m = require "matrix"("0082_matrix.txt")
local n = #m
local cost = {}
for y = 1, n do cost[y] = m[y][1] end
for x = 2, n do
	for y = 1, n do cost[y] = cost[y] + m[y][x] end
	for y = 2, n do cost[y] = math.min(cost[y], cost[y - 1] + m[y][x]) end
	for y = n - 1, 1, -1 do cost[y] = math.min(cost[y], cost[y + 1] + m[y][x]) end
end
local best = math.huge
for y = 1, n do best = math.min(best, cost[y]) end
print(best)
