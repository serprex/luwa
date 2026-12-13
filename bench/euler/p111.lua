-- Project Euler 111: sum of 10 digit primes with the most repeats of each digit
package.path = (arg[0]:match("^(.*/)") or "") .. "lib/?.lua;" .. package.path
local primes = require "primes"
local len = 10
local total = 0
for d = 0, 9 do
	-- fill digits left to right, keeping exactly k of them equal to d
	local sum, found = 0, false
	local function fill(pos, n, left)
		if pos > len then
			if left == 0 and primes.mr64(n) then sum = sum + n found = true end
			return
		end
		local rest = len - pos + 1
		if left == rest then
			if not (pos == 1 and d == 0) then fill(pos + 1, n * 10 + d, left - 1) end
			return
		end
		for x = (pos == 1) and 1 or 0, 9 do
			if x == d then
				if left > 0 then fill(pos + 1, n * 10 + x, left - 1) end
			else
				fill(pos + 1, n * 10 + x, left)
			end
		end
	end
	for k = len - 1, 1, -1 do
		fill(1, 0, k)
		if found then break end
	end
	total = total + sum
end
print(total)
