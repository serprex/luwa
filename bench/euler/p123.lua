-- Project Euler 123: least n where the remainder of (p-1)^n + (p+1)^n mod p^2 exceeds 10^10
package.path = (arg[0]:match("^(.*/)") or "") .. "lib/?.lua;" .. package.path
local primes = require "primes"
-- for odd n the remainder is 2np
local _, list = primes.sieve(300000)
for n = 1, #list, 2 do
	if 2 * n * list[n] > 10000000000 then print(n) break end
end
