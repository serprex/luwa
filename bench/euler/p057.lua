-- Project Euler 57: square root 2 expansions with a longer numerator than denominator
package.path = (arg[0]:match("^(.*/)") or "") .. "lib/?.lua;" .. package.path
local bignum = require "bignum"
-- n/d goes to (n + 2d)/(n + d)
local n, d, count = bignum.new(3), bignum.new(2), 0
for _ = 2, 1000 do
	n, d = bignum.add(n, bignum.muls(d, 2)), bignum.add(n, d)
	if bignum.ndigits(n) > bignum.ndigits(d) then count = count + 1 end
end
print(count)
