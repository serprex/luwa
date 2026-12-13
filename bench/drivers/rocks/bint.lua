-- big integer factorials, fibonacci & modular powers n times; run from bench/private/rocks/bint
local bint = require("bint")(4096)
local n = tonumber(arg[1])
local fact, fib, pw
for _ = 1, n do
	fact = bint.one()
	for i = 2, 300 do fact = fact * i end
	local a, b = bint.zero(), bint.one()
	for _ = 1, 3000 do a, b = b, a + b end
	fib = a
	-- 3^65537 mod (2^1279 - 1), a mersenne prime
	local m = (bint.one() << 1279) - 1
	pw = bint.one()
	local base, e = bint.new(3), 65537
	while e > 0 do
		if e & 1 == 1 then pw = pw * base % m end
		base = base * base % m
		e = e >> 1
	end
end
local fs, bs, ps = tostring(fact), tostring(fib), tostring(pw)
-- 300! starts 30605751221644063603 & has 615 digits, fib(3000) has 627 digits
assert(fs:sub(1, 20) == "30605751221644063603" and #fs == 615)
assert(#bs == 627)
print(#fs, fs:sub(-80, -75), #bs, bs:sub(1, 20), #ps, ps:sub(1, 20))
