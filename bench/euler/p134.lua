-- Project Euler 134: sum of the least n ending in p1 and divisible by p2, for consecutive primes
package.path = (arg[0]:match("^(.*/)") or "") .. "lib/?.lua;" .. package.path
local primes = require "primes"
local _, list = primes.sieve(1000100)
local function inverse(a, m)
	local t, nt, r, nr = 0, 1, m, a % m
	while nr ~= 0 do
		local q = r // nr
		t, nt = nt, t - q * nt
		r, nr = nr, r - q * nr
	end
	return t % m
end
local total = 0
for i = 3, #list - 1 do
	local p1, p2 = list[i], list[i + 1]
	if p1 > 1000000 then break end
	local m = 10
	while m <= p1 do m = m * 10 end
	-- n = p1 + m k, with n = 0 mod p2
	local k = (p2 - p1) % p2 * inverse(m % p2, p2) % p2
	total = total + p1 + m * k
end
print(total)
