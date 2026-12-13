-- Project Euler 45: next triangle number after 40755 that is also pentagonal and hexagonal
local function ispent(x)
	local r = math.floor(math.sqrt(24 * x + 1) + 0.5)
	return r * r == 24 * x + 1 and r % 6 == 5
end
-- every hexagonal number is triangular
local n = 144
while true do
	local h = n * (2 * n - 1)
	if ispent(h) then print(h) break end
	n = n + 1
end
