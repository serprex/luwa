-- Project Euler 112: least number where bouncy numbers reach 99%
local function bouncy(n)
	local up, down, last = false, false, n % 10
	n = n // 10
	while n > 0 do
		local d = n % 10
		if d < last then up = true elseif d > last then down = true end
		if up and down then return true end
		last = d
		n = n // 10
	end
	return false
end
local count, n = 0, 99
repeat
	n = n + 1
	if bouncy(n) then count = count + 1 end
until count * 100 == n * 99
print(n)
