-- Project Euler 56: largest digit sum of a^b for a, b below 100
package.path = (arg[0]:match("^(.*/)") or "") .. "lib/?.lua;" .. package.path
local bignum = require "bignum"
local best = 0
for a = 2, 99 do
	local p = bignum.new(a)
	for _ = 2, 99 do
		p = bignum.muls(p, a)
		local s = bignum.digitsum(p)
		if s > best then best = s end
	end
end
print(best)
