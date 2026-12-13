-- Project Euler 12: first triangle number with over 500 divisors
local function ndiv(n)
	local c, p = 1, 2
	while p * p <= n do
		local e = 0
		while n % p == 0 do n = n // p e = e + 1 end
		c = c * (e + 1)
		p = p + 1
	end
	if n > 1 then c = c * 2 end
	return c
end
-- n(n+1)/2 splits into two coprime halves
local n = 1
while true do
	local a, b = n, n + 1
	if a % 2 == 0 then a = a // 2 else b = b // 2 end
	if ndiv(a) * ndiv(b) > 500 then print(n * (n + 1) // 2) break end
	n = n + 1
end
