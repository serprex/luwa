-- Project Euler 108: least n where 1/x + 1/y = 1/n has over a thousand solutions
-- the count is (divisors of n^2 + 1) / 2
local n = 1
while true do
	local m, d, f = n, 1, 2
	while f * f <= m do
		local e = 0
		while m % f == 0 do m = m // f e = e + 1 end
		d = d * (2 * e + 1)
		f = f + 1
	end
	if m > 1 then d = d * 3 end
	if (d + 1) // 2 > 1000 then print(n) break end
	n = n + 1
end
