-- Project Euler 30: sum of numbers equal to the sum of fifth powers of their digits
local p5 = {}
for d = 0, 9 do p5[d] = d * d * d * d * d end
local total = 0
for n = 10, 6 * p5[9] do
	local s, m = 0, n
	while m > 0 do s = s + p5[m % 10] m = m // 10 end
	if s == n then total = total + n end
end
print(total)
