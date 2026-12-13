-- Project Euler 33: denominator of the product of the four digit cancelling fractions
local function gcd(a, b)
	while b ~= 0 do a, b = b, a % b end
	return a
end
local pn, pd = 1, 1
for n = 10, 99 do
	for d = n + 1, 99 do
		-- n = ab, d = bc, and ab/bc = a/c
		local a, b1, b2, c = n // 10, n % 10, d // 10, d % 10
		if b1 == b2 and c ~= 0 and n * c == d * a then pn, pd = pn * n, pd * d end
	end
end
print(pd // gcd(pn, pd))
