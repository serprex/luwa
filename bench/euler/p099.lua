-- Project Euler 99: line with the largest base^exponent
package.path = (arg[0]:match("^(.*/)") or "") .. "lib/?.lua;" .. package.path
local data = require "data"
local best, bestline, line = -1, 0, 0
for b, e in data("0099_base_exp.txt"):gmatch("(%d+),(%d+)") do
	line = line + 1
	local v = tonumber(e) * math.log(tonumber(b))
	if v > best then best, bestline = v, line end
end
print(bestline)
