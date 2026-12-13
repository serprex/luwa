-- Project Euler 44: smallest difference of pentagonal pair with pentagonal sum and difference
local function pent(n) return n * (3 * n - 1) // 2 end
local function ispent(x)
	local r = math.floor(math.sqrt(24 * x + 1) + 0.5)
	return r * r == 24 * x + 1 and r % 6 == 5
end
local best
for k = 2, 3000 do
	local pk = pent(k)
	for j = k - 1, 1, -1 do
		local pj = pent(j)
		if ispent(pk - pj) and ispent(pk + pj) then best = pk - pj break end
	end
	if best then break end
end
print(best)
