-- Project Euler 113: numbers below a googol that are not bouncy
local function choose(n, k)
	local r = 1
	for i = 1, k do r = r * (n - k + i) // i end
	return r
end
-- increasing plus decreasing, less the repeated digits counted twice and zero
local n = 100
print(choose(n + 9, 9) + choose(n + 10, 10) - 10 * n - 2)
