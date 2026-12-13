-- Project Euler 132: sum of the first 40 prime factors of R(10^9)
package.path = (arg[0]:match("^(.*/)") or "") .. "lib/?.lua;" .. package.path
local primes = require "primes"
-- p divides R(k) when 10^k = 1 mod 9p
local _, list = primes.sieve(200000)
local found, s = 0, 0
for _, p in ipairs(list) do
	if p ~= 3 and primes.powmod(10, 1000000000, 9 * p) == 1 then
		found = found + 1
		s = s + p
		if found == 40 then break end
	end
end
print(s)
