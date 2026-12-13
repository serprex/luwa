-- Project Euler 140: sum of the first thirty golden nuggets of 1, 4, 5, 9, ...
-- A(x) = (x + 3x^2) / (1 - x - x^2) is a whole number n when
-- 5n^2 + 14n + 1 = y^2, that is X^2 - 5y^2 = 44 with X = 5n + 7.
-- Every solution comes from a small one times powers of 9 + 4 sqrt 5
local found = {}
for y = 1, 50 do
	local sq = 5 * y * y + 44
	local X = math.floor(math.sqrt(sq) + 0.5)
	if X * X == sq then
		for _, s in ipairs{X, -X} do
			local a, b = s, y
			for _ = 1, 40 do
				if a > 7 and (a - 7) % 5 == 0 then found[(a - 7) // 5] = true end
				a, b = 9 * a + 20 * b, 4 * a + 9 * b
			end
		end
	end
end
local list = {}
for n in pairs(found) do list[#list + 1] = n end
table.sort(list)
local sum = 0
for i = 1, 30 do sum = sum + list[i] end
print(sum)
