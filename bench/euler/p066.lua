-- Project Euler 66: D up to 1000 whose minimal Pell solution x is largest
package.path = (arg[0]:match("^(.*/)") or "") .. "lib/?.lua;" .. package.path
local bignum = require "bignum"
local best, bestd = {0}, 0
for D = 2, 1000 do
	local a0 = math.floor(math.sqrt(D))
	while a0 * a0 > D do a0 = a0 - 1 end
	while (a0 + 1) * (a0 + 1) <= D do a0 = a0 + 1 end
	if a0 * a0 ~= D then
		-- walk the convergents of sqrt(D) until one solves x^2 - D y^2 = 1
		local m, d, a = 0, 1, a0
		local h1, h0 = bignum.new(a0), bignum.new(1)
		local k1, k0 = bignum.new(1), bignum.new(0)
		while true do
			local lhs = bignum.mul(h1, h1)
			local rhs = bignum.add(bignum.muls(bignum.mul(k1, k1), D), {1})
			if bignum.cmp(lhs, rhs) == 0 then break end
			m = d * a - m
			d = (D - m * m) // d
			a = (a0 + m) // d
			h1, h0 = bignum.add(bignum.muls(h1, a), h0), h1
			k1, k0 = bignum.add(bignum.muls(k1, a), k0), k1
		end
		if bignum.cmp(h1, best) > 0 then best, bestd = h1, D end
	end
end
print(bestd)
