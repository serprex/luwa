-- Project Euler 118: sets of primes using each digit 1 to 9 exactly once
package.path = (arg[0]:match("^(.*/)") or "") .. "lib/?.lua;" .. package.path
local primes = require "primes"
local digits = {1, 2, 3, 4, 5, 6, 7, 8, 9}
local count = 0
-- split each permutation into increasing primes, so each set is counted once
local function split(pos, last)
	if pos > 9 then count = count + 1 return end
	local v = 0
	for i = pos, 9 do
		v = v * 10 + digits[i]
		if v > last and primes.mr(v) then split(i + 1, v) end
	end
end
local function perm(k)
	if k > 9 then split(1, 0) return end
	for i = k, 9 do
		digits[k], digits[i] = digits[i], digits[k]
		perm(k + 1)
		digits[k], digits[i] = digits[i], digits[k]
	end
end
perm(1)
print(count)
