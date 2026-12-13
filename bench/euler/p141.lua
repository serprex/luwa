-- Project Euler 141: sum of square n below 10^12 where n's divisor, quotient and
-- remainder are a geometric series
-- the terms are r, r a/b, r a^2/b^2 with a > b coprime, so r = c b^2 and
-- n = a^3 b c^2 + b^2 c
local lim = 1000000000000
local function gcd(a, b) while b > 0 do a, b = b, a % b end return a end
local function issquare(n)
	local s = math.floor(math.sqrt(n))
	while s * s > n do s = s - 1 end
	while (s + 1) * (s + 1) <= n do s = s + 1 end
	return s * s == n
end
local seen, sum = {}, 0
local a = 2
while a * a * a + 1 < lim do
	for b = 1, a - 1 do
		if a * a * a * b + b * b >= lim then break end
		if gcd(a, b) == 1 then
			local c = 1
			while true do
				local n = a * a * a * b * c * c + b * b * c
				if n >= lim then break end
				if not seen[n] and issquare(n) then seen[n] = true sum = sum + n end
				c = c + 1
			end
		end
	end
	a = a + 1
end
print(sum)
