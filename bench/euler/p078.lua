-- Project Euler 78: least n whose partition count is divisible by a million
-- Euler's pentagonal number recurrence, mod a million
local p = {[0] = 1}
local n = 0
repeat
	n = n + 1
	local s, k = 0, 1
	while true do
		local g1 = k * (3 * k - 1) // 2
		if g1 > n then break end
		local g2 = g1 + k
		local sign = k % 2 == 1 and 1 or -1
		s = s + sign * p[n - g1]
		if g2 <= n then s = s + sign * p[n - g2] end
		k = k + 1
	end
	p[n] = s % 1000000
until p[n] == 0
print(n)
