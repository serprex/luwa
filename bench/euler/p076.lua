-- Project Euler 76: ways to write 100 as a sum of at least two positive integers
local ways = {[0] = 1}
for i = 1, 100 do ways[i] = 0 end
for k = 1, 99 do
	for i = k, 100 do ways[i] = ways[i] + ways[i - k] end
end
print(ways[100])
