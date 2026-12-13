-- Project Euler 130: sum of the first 25 composites n where A(n) divides n - 1
package.path = (arg[0]:match("^(.*/)") or "") .. "lib/?.lua;" .. package.path
local primes = require "primes"
local function A(n)
	local r, k = 1, 1
	while r ~= 0 do r = (r * 10 + 1) % n k = k + 1 end
	return k
end
local found, s, n = 0, 0, 1
while found < 25 do
	n = n + 2
	if n % 5 ~= 0 and not primes.isprime(n) and (n - 1) % A(n) == 0 then
		found = found + 1
		s = s + n
	end
end
print(s)
