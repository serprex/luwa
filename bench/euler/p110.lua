-- Project Euler 110: least n where 1/x + 1/y = 1/n has over four million solutions
-- the count is (d(n^2) + 1) / 2, and for n = product of p_i^a_i, d(n^2) is the
-- product of 2 a_i + 1. The least n uses the smallest primes with exponents
-- that never go up, so search those
local ps = {2, 3, 5, 7, 11, 13, 17, 19, 23, 29, 31, 37, 41, 43, 47}
local need = 2 * 4000000 - 1
local best = 1
for _, p in ipairs(ps) do best = best * p end

local function search(i, maxe, n, d)
	if d > need then
		if n < best then best = n end
		return
	end
	local p = ps[i]
	if not p then return end
	for e = 1, maxe do
		if n > best // p then return end
		n = n * p
		search(i + 1, e, n, d * (2 * e + 1))
	end
end
search(1, 40, 1, 1)
print(best)
