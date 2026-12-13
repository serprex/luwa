-- Project Euler 80: total of the first 100 digits of irrational square roots up to 100
package.path = (arg[0]:match("^(.*/)") or "") .. "lib/?.lua;" .. package.path
local bignum = require "bignum"
local total = 0
for n = 1, 100 do
	local r = math.floor(math.sqrt(n))
	if r * r ~= n then
		-- digit by digit square root: p is the root so far, c the remainder
		local p, c = bignum.new(0), bignum.new(n)
		local first = true
		for _ = 1, 100 do
			if not first then c = bignum.muls(c, 100) end
			first = false
			local p20 = bignum.muls(p, 20)
			local x = 9
			local y
			while true do
				y = bignum.muls(bignum.add(p20, bignum.new(x)), x)
				if bignum.cmp(y, c) <= 0 then break end
				x = x - 1
			end
			c = bignum.sub(c, y)
			p = bignum.add(bignum.muls(p, 10), bignum.new(x))
			total = total + x
		end
	end
end
print(total)
