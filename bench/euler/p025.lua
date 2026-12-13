-- Project Euler 25: index of the first Fibonacci number with 1000 digits
package.path = (arg[0]:match("^(.*/)") or "") .. "lib/?.lua;" .. package.path
local bignum = require "bignum"
local a, b, i = bignum.new(1), bignum.new(1), 2
while bignum.ndigits(b) < 1000 do
	a, b = b, bignum.add(a, b)
	i = i + 1
end
print(i)
