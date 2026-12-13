-- Project Euler 106: subset pairs needing an equality test for a 12 element special sum set
local function choose(n, k)
	local r = 1
	for i = 1, k do r = r * (n - k + i) // i end
	return r
end
-- pairs of k element subsets, less the ones whose elements already interleave in order (Catalan)
local n, total = 12, 0
for k = 2, n // 2 do
	local pairs = choose(2 * k, k) // 2 - choose(2 * k, k) // (k + 1)
	total = total + choose(n, 2 * k) * pairs
end
print(total)
