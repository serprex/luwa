-- Project Euler 20: digit sum of 100!
package.path = (arg[0]:match("^(.*/)") or "") .. "lib/?.lua;" .. package.path
local bignum = require "bignum"
local f = bignum.new(1)
for k = 2, 100 do f = bignum.muls(f, k) end
print(bignum.digitsum(f))
