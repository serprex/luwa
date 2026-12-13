-- Checks for "special sum sets" (Project Euler 103, 105)
local M = {}

-- true if no two disjoint subsets have equal sums and bigger subsets have bigger sums
function M.special(set)
	local n = #set
	local sorted = {table.unpack(set)}
	table.sort(sorted)
	-- the k smallest plus one must beat the k - 1 largest
	local lo, hi = sorted[1], 0
	for k = 1, (n - 1) // 2 do
		lo = lo + sorted[k + 1]
		hi = hi + sorted[n - k + 1]
		if lo <= hi then return false end
	end
	-- every subset has a different sum
	local seen = {}
	for mask = 1, (1 << n) - 1 do
		local s = 0
		for i = 1, n do if mask & (1 << (i - 1)) ~= 0 then s = s + set[i] end end
		if seen[s] then return false end
		seen[s] = true
	end
	return true
end

return M
