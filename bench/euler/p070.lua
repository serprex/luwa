-- Project Euler 70: n below 10^7 with phi(n) a permutation of n and least n / phi(n)
package.path = (arg[0]:match("^(.*/)") or "") .. "lib/?.lua;" .. package.path
local primes = require "primes"
local function key(n)
	local c = {0, 0, 0, 0, 0, 0, 0, 0, 0, 0}
	while n > 0 do c[n % 10 + 1] = c[n % 10 + 1] + 1 n = n // 10 end
	return table.concat(c, ",")
end
-- the best n is a product of two primes near sqrt(10^7)
local _, list = primes.sieve(5000)
local bestn, bestr = 0, math.huge
for i = 1, #list do
	local p = list[i]
	if p > 1000 then
		for j = i, #list do
			local q = list[j]
			local n = p * q
			if n >= 10000000 then break end
			local phi = (p - 1) * (q - 1)
			if n / phi < bestr and key(n) == key(phi) then bestn, bestr = n, n / phi end
		end
	end
end
print(bestn)
