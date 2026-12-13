-- Project Euler 125: sum of palindromes below 10^8 that are sums of consecutive squares
local lim = 100000000
local function ispal(n)
	local r, m = 0, n
	while m > 0 do r = r * 10 + m % 10 m = m // 10 end
	return r == n
end
local seen, total = {}, 0
for a = 1, 10000 do
	local s = a * a
	for b = a + 1, 10000 do
		s = s + b * b
		if s >= lim then break end
		if not seen[s] and ispal(s) then seen[s] = true total = total + s end
	end
end
print(total)
