-- Project Euler 41: largest pandigital prime
package.path = (arg[0]:match("^(.*/)") or "") .. "lib/?.lua;" .. package.path
local primes = require "primes"
-- 8 and 9 digit pandigitals are divisible by 3, so try 7 digits down
local best = 0
local function perm(digits, used, n, v)
	for d = n, 1, -1 do
		if not used[d] then
			used[d] = true
			local x = digits * 10 + d
			if v + 1 == n then
				if x > best and primes.isprime(x) then best = x end
			else
				perm(x, used, n, v + 1)
			end
			used[d] = false
		end
	end
end
for n = 7, 1, -1 do
	perm(0, {}, n, 0)
	if best > 0 then break end
end
print(best)
