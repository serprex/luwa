-- Project Euler 139: Pythagorean triangles with perimeter below 10^8 whose square tiles the hole
-- only multiples of triangles with legs a and a + 1 work, those follow a Pell recurrence
local lim = 100000000
local a, c, total = 3, 5, 0
while a + a + 1 + c < lim do
	total = total + (lim - 1) // (2 * a + 1 + c)
	a, c = 3 * a + 2 * c + 1, 4 * a + 3 * c + 2
end
print(total)
