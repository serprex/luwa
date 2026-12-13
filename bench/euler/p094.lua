-- Project Euler 94: sum of perimeters up to a billion of almost equilateral triangles with integer area
-- sides (a, a, a +- 1) with integer area come from x^2 - 3y^2 = 1, where a = (2x +- 1) / 3
local lim = 1000000000
local x, y, total = 2, 1, 0
while true do
	x, y = 2 * x + 3 * y, x + 2 * y
	if (2 * x + 1) % 3 == 0 then
		local p = 3 * ((2 * x + 1) // 3) + 1
		if p <= lim then total = total + p end
	end
	if (2 * x - 1) % 3 == 0 then
		local p = 3 * ((2 * x - 1) // 3) - 1
		if p <= lim then total = total + p end
	end
	if 2 * x - 1 > lim then break end
end
print(total)
