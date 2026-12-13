-- Project Euler 48: last ten digits of 1^1 + 2^2 + ... + 1000^1000
local m = 10000000000
-- a * b mod m without overflow, splitting b into 5 digit halves
local function mulmod(a, b)
	local hi, lo = b // 100000, b % 100000
	return (a * hi % m * 100000 + a * lo) % m
end
local s = 0
for i = 1, 1000 do
	local p = 1
	for _ = 1, i do p = mulmod(p, i) end
	s = (s + p) % m
end
print(s)
