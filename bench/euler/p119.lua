-- Project Euler 119: 30th number that is a power of its digit sum
local found = {}
for s = 2, 100 do
	local p = s
	while p < 10 ^ 15 do
		p = p * s
		local m, ds = p, 0
		while m > 0 do ds = ds + m % 10 m = m // 10 end
		if ds == s then found[#found + 1] = p end
	end
end
table.sort(found)
print(found[30])
