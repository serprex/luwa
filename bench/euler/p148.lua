-- Project Euler 148: entries not divisible by 7 in the first billion rows of Pascal's triangle
-- row n has the product of (base 7 digits + 1) such entries
local function count(n)
	-- rows 0 .. n-1
	if n == 0 then return 0 end
	local p = 1
	while p * 7 <= n do p = p * 7 end
	local top, rest = n // p, n % p
	-- full blocks of p rows: each holds 28^log7(p) and is scaled by digit + 1
	local full = 1
	local q = p
	while q > 1 do full = full * 28 q = q // 7 end
	return full * (top * (top + 1) // 2) + (top + 1) * count(rest)
end
print(count(1000000000))
