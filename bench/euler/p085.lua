-- Project Euler 85: area of the grid with closest to two million rectangles
local best, area = math.huge, 0
for w = 1, 2000 do
	for h = 1, w do
		local r = w * (w + 1) * h * (h + 1) // 4
		local diff = math.abs(r - 2000000)
		if diff < best then best, area = diff, w * h end
		if r > 2000000 then break end
	end
end
print(area)
