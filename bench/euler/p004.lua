-- Project Euler 4: largest palindrome made from the product of two 3-digit numbers
local function ispal(n)
	local r, m = 0, n
	while m > 0 do r = r * 10 + m % 10 m = m // 10 end
	return r == n
end
local best = 0
for a = 999, 100, -1 do
	if a * 999 <= best then break end
	for b = 999, a, -1 do
		local p = a * b
		if p <= best then break end
		if ispal(p) then best = p end
	end
end
print(best)
