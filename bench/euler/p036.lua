-- Project Euler 36: sum of numbers below a million palindromic in base 10 and 2
local function ispal(n, b)
	local r, m = 0, n
	while m > 0 do r = r * b + m % b m = m // b end
	return r == n
end
local s = 0
for n = 1, 999999, 2 do
	if ispal(n, 10) and ispal(n, 2) then s = s + n end
end
print(s)
