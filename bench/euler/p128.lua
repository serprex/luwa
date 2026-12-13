-- Project Euler 128: 2000th tile in the hexagon spiral with three prime differences
-- past the first ring only the first and last tile of a ring can have three,
-- ring r starts at 3r(r - 1) + 2 and ends at 3r(r + 1) + 1
package.path = (arg[0]:match("^(.*/)") or "") .. "lib/?.lua;" .. package.path
local isprime = require "primes".isprime
local target = 2000
local count = 1 -- tile 1
local r = 1
while true do
	if isprime(6 * r - 1) and isprime(6 * r + 1) and isprime(12 * r + 5) then
		count = count + 1
		if count == target then print(3 * r * (r - 1) + 2) break end
	end
	if r > 1 and isprime(6 * r - 1) and isprime(6 * r + 5) and isprime(12 * r - 7) then
		count = count + 1
		if count == target then print(3 * r * (r + 1) + 1) break end
	end
	r = r + 1
end
