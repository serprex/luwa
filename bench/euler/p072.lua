-- Project Euler 72: reduced proper fractions with denominators up to a million
package.path = (arg[0]:match("^(.*/)") or "") .. "lib/?.lua;" .. package.path
local primes = require "primes"
local phi = primes.totients(1000000)
local s = 0
for i = 2, 1000000 do s = s + phi[i] end
print(s)
