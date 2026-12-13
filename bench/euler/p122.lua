-- Project Euler 122: sum of the fewest multiplications to reach n^k for k up to 200
-- search chains where each new exponent adds the last one to an earlier one,
-- dropping a chain once it reaches a number later than the best chain did
local lim = 200
local cost = {}
for i = 1, lim do cost[i] = math.huge end
local chain = {}
local function grow(depth)
	local last = chain[depth]
	if last > lim or depth > cost[last] then return end
	cost[last] = depth
	for i = depth, 1, -1 do
		chain[depth + 1] = last + chain[i]
		grow(depth + 1)
	end
end
chain[1] = 1
grow(1)
local sum = 0
for i = 1, lim do sum = sum + cost[i] - 1 end
print(sum)
