-- Project Euler 58: side length where the spiral diagonal prime ratio drops below 10%
package.path = (arg[0]:match("^(.*/)") or "") .. "lib/?.lua;" .. package.path
local primes = require "primes"
local np, total, v, side = 0, 1, 1, 1
repeat
	side = side + 2
	for _ = 1, 4 do
		v = v + side - 1
		if primes.mr(v) then np = np + 1 end
	end
	total = total + 4
until np * 10 < total
print(side)
