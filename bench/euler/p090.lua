-- Project Euler 90: cube digit arrangements that show every square below 100
local cubes = {}
-- every 6 digit subset of 0 to 9 as a bit mask, 6 and 9 count as each other
for mask = 0, 1023 do
	local bits, m = 0, mask
	while m > 0 do bits = bits + (m & 1) m = m >> 1 end
	if bits == 6 then
		local c = mask
		if c & (1 << 6) ~= 0 or c & (1 << 9) ~= 0 then c = c | (1 << 6) | (1 << 9) end
		cubes[#cubes + 1] = c
	end
end
local squares = {{0, 1}, {0, 4}, {0, 9}, {1, 6}, {2, 5}, {3, 6}, {4, 9}, {6, 4}, {8, 1}}
local count = 0
for i = 1, #cubes do
	for j = i, #cubes do
		local a, b, ok = cubes[i], cubes[j], true
		for _, s in ipairs(squares) do
			local x, y = 1 << s[1], 1 << s[2]
			if not ((a & x ~= 0 and b & y ~= 0) or (a & y ~= 0 and b & x ~= 0)) then ok = false break end
		end
		if ok then count = count + 1 end
	end
end
print(count)
