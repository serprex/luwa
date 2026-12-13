-- Project Euler 144: times a laser bounces in the white cell 4x^2 + y^2 = 100
local x0, y0, x1, y1 = 0.0, 10.1, 1.4, -9.6
local count = 0
while not (x1 >= -0.01 and x1 <= 0.01 and y1 > 0) do
	count = count + 1
	-- reflect the beam about the normal at (x1, y1)
	local dx, dy = x1 - x0, y1 - y0
	local nx, ny = 4 * x1, y1
	local k = 2 * (dx * nx + dy * ny) / (nx * nx + ny * ny)
	dx, dy = dx - k * nx, dy - k * ny
	-- next hit: solve 4(x1 + t dx)^2 + (y1 + t dy)^2 = 100 for t other than 0
	local t = -(8 * x1 * dx + 2 * y1 * dy) / (4 * dx * dx + dy * dy)
	x0, y0, x1, y1 = x1, y1, x1 + t * dx, y1 + t * dy
end
print(count)
