-- Project Euler 97: last ten digits of 28433 * 2^7830457 + 1
local m = 10000000000
local p, b, e = 1, 2, 7830457
-- a * b mod m without overflow, splitting b into 5 digit halves
local function mulmod(a, x)
	return (a * (x // 100000) % m * 100000 + a * (x % 100000)) % m
end
while e > 0 do
	if e % 2 == 1 then p = mulmod(p, b) end
	b = mulmod(b, b)
	e = e // 2
end
print((mulmod(p, 28433) + 1) % m)
