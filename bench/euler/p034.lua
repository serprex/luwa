-- Project Euler 34: sum of numbers equal to the sum of the factorials of their digits
local f = {[0] = 1}
for i = 1, 9 do f[i] = f[i - 1] * i end
local total = 0
for n = 10, 7 * f[9] do
	local s, m = 0, n
	while m > 0 do s = s + f[m % 10] m = m // 10 end
	if s == n then total = total + n end
end
print(total)
