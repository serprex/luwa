-- Project Euler 88: sum of minimal product-sum numbers for 2 <= k <= 12000
local kmax = 12000
local best = {}
-- build products of factors >= 2, k = factors + (product - sum) ones
local function go(prod, sum, nf, start)
	local k = prod - sum + nf
	if k > kmax then return end
	if nf > 1 and (not best[k] or prod < best[k]) then best[k] = prod end
	for f = start, 2 * kmax // prod do
		go(prod * f, sum + f, nf + 1, f)
	end
end
go(1, 0, 0, 2)
local seen, s = {}, 0
for k = 2, kmax do
	local v = best[k]
	if not seen[v] then seen[v] = true s = s + v end
end
print(s)
