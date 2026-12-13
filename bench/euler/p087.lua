-- Project Euler 87: numbers below 50 million that are a prime square plus cube plus fourth power
package.path = (arg[0]:match("^(.*/)") or "") .. "lib/?.lua;" .. package.path
local primes = require "primes"
local lim = 50000000
local _, list = primes.sieve(7072)
local seen, count = {}, 0
for _, a in ipairs(list) do
	local a4 = a * a * a * a
	if a4 >= lim then break end
	for _, b in ipairs(list) do
		local b3 = b * b * b
		if a4 + b3 >= lim then break end
		for _, c in ipairs(list) do
			local v = a4 + b3 + c * c
			if v >= lim then break end
			if not seen[v] then seen[v] = true count = count + 1 end
		end
	end
end
print(count)
