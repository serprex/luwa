-- Project Euler 50: prime below a million that is the sum of the most consecutive primes
package.path = (arg[0]:match("^(.*/)") or "") .. "lib/?.lua;" .. package.path
local primes = require "primes"
local lim = 1000000
local comp, list = primes.sieve(lim)
local pre = {[0] = 0}
for i = 1, #list do pre[i] = pre[i - 1] + list[i] end
local best, bestp = 0, 0
for i = 0, #list do
	for j = i + best + 1, #list do
		local s = pre[j] - pre[i]
		if s >= lim then break end
		if not comp[s] then best, bestp = j - i, s end
	end
end
print(bestp)
