-- Project Euler 23: sum of numbers that are not the sum of two abundant numbers
package.path = (arg[0]:match("^(.*/)") or "") .. "lib/?.lua;" .. package.path
local primes = require "primes"
local lim = 28123
local d = primes.divsums(lim)
local ab = {}
for i = 12, lim do if d[i] > i then ab[#ab + 1] = i end end
local can = {}
for i = 1, #ab do
	local a = ab[i]
	for j = i, #ab do
		local s = a + ab[j]
		if s > lim then break end
		can[s] = true
	end
end
local s = 0
for i = 1, lim do if not can[i] then s = s + i end end
print(s)
