-- Project Euler 115: least row length where blocks at least 50 long give over a million fillings
local m = 50
local f = {[0] = 1}
local n = 0
repeat
	n = n + 1
	local s = f[n - 1]
	for len = m, n do
		if len == n then s = s + 1 else s = s + f[n - len - 1] end
	end
	f[n] = s
until s > 1000000
print(n)
