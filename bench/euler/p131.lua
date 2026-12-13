-- Project Euler 131: primes below a million where n^3 + n^2 p is a cube
package.path = (arg[0]:match("^(.*/)") or "") .. "lib/?.lua;" .. package.path
local primes = require "primes"
-- p is a difference of consecutive cubes
local count, k = 0, 1
while true do
	local p = 3 * k * k + 3 * k + 1
	if p >= 1000000 then break end
	if primes.isprime(p) then count = count + 1 end
	k = k + 1
end
print(count)
