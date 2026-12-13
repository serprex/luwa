-- Project Euler 35: circular primes below a million
package.path = (arg[0]:match("^(.*/)") or "") .. "lib/?.lua;" .. package.path
local primes = require "primes"
local comp, list = primes.sieve(999999)
local count = 0
for _, p in ipairs(list) do
	local digits, m, pow = 0, p, 1
	while m >= 10 do m = m // 10 digits = digits + 1 pow = pow * 10 end
	local r, ok = p, true
	for _ = 1, digits do
		r = r % 10 * pow + r // 10
		if comp[r] then ok = false break end
	end
	if ok then count = count + 1 end
end
print(count)
