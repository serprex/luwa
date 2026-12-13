-- Project Euler 77: first number writable as a sum of primes in over 5000 ways
package.path = (arg[0]:match("^(.*/)") or "") .. "lib/?.lua;" .. package.path
local primes = require "primes"
local _, list = primes.sieve(1000)
local lim = 1000
local ways = {[0] = 1}
for i = 1, lim do ways[i] = 0 end
for _, p in ipairs(list) do
	for i = p, lim do ways[i] = ways[i] + ways[i - p] end
end
for i = 2, lim do
	if ways[i] > 5000 then print(i) break end
end
