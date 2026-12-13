-- Project Euler 63: n digit positive integers that are also nth powers
-- 9^n has n digits while n * log10(9) > n - 1
local count = 0
for a = 1, 9 do
	local n = 1
	while math.floor(n * math.log(a, 10)) + 1 == n do
		count = count + 1
		n = n + 1
	end
end
print(count)
