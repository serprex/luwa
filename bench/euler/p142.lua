-- Project Euler 142: least x + y + z where all their sums and differences in pairs are squares
-- take x + y = a^2, x + z = c^2, y + z = e^2. Then a^2 - c^2, c^2 - e^2 and a^2 - e^2
-- must be squares too, and a^2 + c^2 + e^2 = 2(x + y + z)
local function issquare(n)
	local s = math.floor(math.sqrt(n) + 0.5)
	return s * s == n
end
local best = math.huge
local a = 3
while a * a // 2 < best do
	for c = a - 1, 2, -1 do
		if issquare(a * a - c * c) then
			for e = c - 1, 1, -1 do
				local s2 = a * a + c * c + e * e
				if s2 % 2 == 0 and issquare(c * c - e * e) and issquare(a * a - e * e) then
					local s = s2 // 2
					local z = s - a * a
					if z > 0 and s < best then best = s end
				end
			end
		end
	end
	a = a + 1
end
print(best)
