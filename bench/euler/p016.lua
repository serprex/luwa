-- Project Euler 16: digit sum of 2^1000
package.path = (arg[0]:match("^(.*/)") or "") .. "lib/?.lua;" .. package.path
local bignum = require "bignum"
print(bignum.digitsum(bignum.pow(bignum.new(2), 1000)))
