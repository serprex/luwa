-- Project Euler 95: smallest member of the longest amicable chain with elements up to a million
package.path = (arg[0]:match("^(.*/)") or "") .. "lib/?.lua;" .. package.path
local primes = require "primes"
local lim = 1000000
local d = primes.divsums(lim)
local done = {}
local best, bestmin = 0, 0
for start = 2, lim do
	if not done[start] then
		local pos, path, n = {}, {}, start
		while n >= 2 and n <= lim and not done[n] and not pos[n] do
			pos[n] = #path + 1
			path[#path + 1] = n
			n = d[n]
		end
		if pos[n] then
			local len, mn = #path - pos[n] + 1, n
			for i = pos[n], #path do if path[i] < mn then mn = path[i] end end
			if len > best then best, bestmin = len, mn end
		end
		for _, v in ipairs(path) do done[v] = true end
	end
end
print(bestmin)
