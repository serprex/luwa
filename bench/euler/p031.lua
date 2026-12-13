-- Project Euler 31: ways to make 2 pounds from British coins
local ways = {[0] = 1}
for i = 1, 200 do ways[i] = 0 end
for _, c in ipairs{1, 2, 5, 10, 20, 50, 100, 200} do
	for i = c, 200 do ways[i] = ways[i] + ways[i - c] end
end
print(ways[200])
