-- Project Euler 133: sum of primes below 100000 that never divide R(10^n)
package.path = (arg[0]:match("^(.*/)") or "") .. "lib/?.lua;" .. package.path
local primes = require "primes"
local _, list = primes.sieve(99999)
local s = 0
for _, p in ipairs(list) do
	-- 10^16 holds every power of 2 and 5 that can matter
	if p == 3 or primes.powmod(10, 10000000000000000, 9 * p) ~= 1 then s = s + p end
end
print(s)
