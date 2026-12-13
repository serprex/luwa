-- Project Euler 64: square roots up to 10000 with an odd continued fraction period
local count = 0
for n = 2, 10000 do
	local a0 = math.floor(math.sqrt(n))
	while a0 * a0 > n do a0 = a0 - 1 end
	while (a0 + 1) * (a0 + 1) <= n do a0 = a0 + 1 end
	if a0 * a0 ~= n then
		local m, d, a, period = 0, 1, a0, 0
		repeat
			m = d * a - m
			d = (n - m * m) // d
			a = (a0 + m) // d
			period = period + 1
		until a == 2 * a0
		if period % 2 == 1 then count = count + 1 end
	end
end
print(count)
