-- Project Euler 24: millionth lexicographic permutation of 0 to 9
local left = {0, 1, 2, 3, 4, 5, 6, 7, 8, 9}
local fact = {[0] = 1}
for i = 1, 9 do fact[i] = fact[i - 1] * i end
local k, out = 1000000 - 1, {}
for i = 9, 0, -1 do
	local idx = k // fact[i]
	k = k % fact[i]
	out[#out + 1] = table.remove(left, idx + 1)
end
print(table.concat(out))
