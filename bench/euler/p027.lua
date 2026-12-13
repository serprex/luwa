-- Project Euler 27: product of coefficients of the quadratic making the most primes
package.path = (arg[0]:match("^(.*/)") or "") .. "lib/?.lua;" .. package.path
local primes = require "primes"
local comp = primes.sieve(2000000)
local best, prod = 0, 0
for a = -999, 999 do
	for b = 2, 1000 do
		if not comp[b] then
			local n = 0
			while true do
				local v = n * n + a * n + b
				if v < 2 or comp[v] then break end
				n = n + 1
			end
			if n > best then best, prod = n, a * b end
		end
	end
end
print(prod)
