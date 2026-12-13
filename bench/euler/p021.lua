-- Project Euler 21: sum of amicable numbers below 10000
package.path = (arg[0]:match("^(.*/)") or "") .. "lib/?.lua;" .. package.path
local primes = require "primes"
local d = primes.divsums(30000)
local s = 0
for a = 2, 9999 do
	local b = d[a]
	if b ~= a and b <= 30000 and d[b] == a then s = s + a end
end
print(s)
