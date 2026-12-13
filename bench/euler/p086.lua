-- Project Euler 86: least M where over a million cuboids up to M have an integer shortest path
local count, m = 0, 0
while count <= 1000000 do
	m = m + 1
	-- m is the longest side, s = a + b the other two
	for s = 2, 2 * m do
		local d2 = s * s + m * m
		local d = math.floor(math.sqrt(d2) + 0.5)
		if d * d == d2 then
			if s <= m then count = count + s // 2
			else count = count + m - (s + 1) // 2 + 1 end
		end
	end
end
print(m)
