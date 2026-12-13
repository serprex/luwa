-- Project Euler 65: digit sum of the numerator of the 100th convergent of e
package.path = (arg[0]:match("^(.*/)") or "") .. "lib/?.lua;" .. package.path
local bignum = require "bignum"
-- e = [2; 1, 2, 1, 1, 4, 1, 1, 6, ...], h(k) = a(k) h(k-1) + h(k-2)
local h1, h2 = bignum.new(2), bignum.new(1)
for k = 2, 100 do
	local a = k % 3 == 0 and 2 * k // 3 or 1
	h1, h2 = bignum.add(bignum.muls(h1, a), h2), h1
end
print(bignum.digitsum(h1))
