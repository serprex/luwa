-- Project Euler 71: numerator of the fraction just left of 3/7 for denominators up to a million
local bn, bd = 0, 1
for d = 2, 1000000 do
	local n = (3 * d - 1) // 7
	if n * bd > bn * d then bn, bd = n, d end
end
local function gcd(a, b)
	while b ~= 0 do a, b = b, a % b end
	return a
end
print(bn // gcd(bn, bd))
