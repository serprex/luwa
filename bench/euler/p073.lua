-- Project Euler 73: reduced fractions between 1/3 and 1/2 with denominators up to 12000
-- walk the Farey sequence from 1/3
local n = 12000
local a, b = 1, 3
-- the term after 1/3: c/d with 3c - d = 1 and d as large as possible
local d = n - (n + 1) % 3
local c = (d + 1) // 3
local count = 0
while not (c == 1 and d == 2) do
	count = count + 1
	local k = (n + b) // d
	a, b, c, d = c, d, k * c - a, k * d - b
end
print(count)
