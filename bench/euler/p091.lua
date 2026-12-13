-- Project Euler 91: right triangles with one corner at the origin on a 50x50 grid
local n, count = 50, 0
for p = 1, (n + 1) * (n + 1) - 1 do
	local x1, y1 = p // (n + 1), p % (n + 1)
	-- q after p, so each pair is counted once
	for q = p + 1, (n + 1) * (n + 1) - 1 do
		local x2, y2 = q // (n + 1), q % (n + 1)
		local a = x1 * x1 + y1 * y1
		local b = x2 * x2 + y2 * y2
		local c = (x1 - x2) * (x1 - x2) + (y1 - y2) * (y1 - y2)
		if a + b == c or a + c == b or b + c == a then count = count + 1 end
	end
end
print(count)
