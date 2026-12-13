-- Project Euler 75: lengths up to 1.5 million that form exactly one right triangle
local lim = 1500000
local count = {}
local function gcd(a, b)
	while b ~= 0 do a, b = b, a % b end
	return a
end
-- primitive triples from Euclid's formula, then their multiples
for m = 2, math.floor(math.sqrt(lim / 2)) do
	for n = (m % 2) + 1, m - 1, 2 do
		if gcd(m, n) == 1 then
			local p = 2 * m * (m + n)
			for l = p, lim, p do count[l] = (count[l] or 0) + 1 end
		end
	end
end
local s = 0
for _, c in pairs(count) do if c == 1 then s = s + 1 end end
print(s)
