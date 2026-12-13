-- Project Euler 102: triangles that contain the origin
package.path = (arg[0]:match("^(.*/)") or "") .. "lib/?.lua;" .. package.path
local data = require "data"
local function cross(ax, ay, bx, by) return ax * by - ay * bx end
local count = 0
for line in data("0102_triangles.txt"):gmatch("[^\r\n]+") do
	local v = {}
	for n in line:gmatch("-?%d+") do v[#v + 1] = tonumber(n) end
	local d1 = cross(v[1], v[2], v[3], v[4])
	local d2 = cross(v[3], v[4], v[5], v[6])
	local d3 = cross(v[5], v[6], v[1], v[2])
	if (d1 > 0 and d2 > 0 and d3 > 0) or (d1 < 0 and d2 < 0 and d3 < 0) then count = count + 1 end
end
print(count)
