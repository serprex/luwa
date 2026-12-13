-- Project Euler 49: the other 4 digit prime permutation arithmetic sequence
package.path = (arg[0]:match("^(.*/)") or "") .. "lib/?.lua;" .. package.path
local primes = require "primes"
local comp = primes.sieve(9999)
local function key(n)
	local t = {}
	for c in tostring(n):gmatch(".") do t[#t + 1] = c end
	table.sort(t)
	return table.concat(t)
end
for a = 1000, 9999 do
	if not comp[a] and a ~= 1487 then
		for step = 2, (9999 - a) // 2, 2 do
			local b, c = a + step, a + 2 * step
			if not comp[b] and not comp[c] and key(a) == key(b) and key(a) == key(c) then
				print(a .. b .. c)
			end
		end
	end
end
