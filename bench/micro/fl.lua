-- float math in a loop
local x, y, vx = 1.0, 0.0, 0.001
for i = 1, 2e7 do
	x = x + vx * y
	y = y - vx * x
end
print(string.format('%.6f %.6f', x, y))
