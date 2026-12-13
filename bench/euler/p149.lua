-- Project Euler 149: largest sum of adjacent numbers in any direction in a 2000x2000 table
local n = 2000
local s = {}
for k = 1, 55 do s[k] = (100003 - 200003 * k + 300007 * k * k * k) % 1000000 - 500000 end
for k = 56, n * n do s[k] = (s[k - 24] + s[k - 55] + 1000000) % 1000000 - 500000 end
local function at(r, c) return s[r * n + c + 1] end
local best = 0
-- Kadane along a line starting at (r, c) stepping (dr, dc)
local function line(r, c, dr, dc)
	local cur = 0
	while r >= 0 and r < n and c >= 0 and c < n do
		cur = cur + at(r, c)
		if cur < 0 then cur = 0 end
		if cur > best then best = cur end
		r, c = r + dr, c + dc
	end
end
for i = 0, n - 1 do
	line(i, 0, 0, 1)
	line(0, i, 1, 0)
	line(i, 0, 1, 1)
	line(0, i, 1, 1)
	line(i, n - 1, 1, -1)
	line(0, i, 1, -1)
end
print(best)
