-- Project Euler 29: distinct terms of a^b for 2 <= a, b <= 100
package.path = (arg[0]:match("^(.*/)") or "") .. "lib/?.lua;" .. package.path
local bignum = require "bignum"
local seen, n = {}, 0
for a = 2, 100 do
	local p = bignum.new(a)
	for _ = 2, 100 do
		p = bignum.muls(p, a)
		local k = bignum.tostr(p)
		if not seen[k] then seen[k] = true n = n + 1 end
	end
end
print(n)
