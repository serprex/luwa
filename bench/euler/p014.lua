-- Project Euler 14: start below a million with the longest Collatz chain
local lim = 1000000
local len = {[1] = 1}
local best, bestn = 0, 0
for i = 2, lim - 1 do
	local n, steps = i, 0
	while n >= i do
		if n % 2 == 0 then n = n // 2 else n = 3 * n + 1 end
		steps = steps + 1
	end
	local l = steps + len[n]
	len[i] = l
	if l > best then best, bestn = l, i end
end
print(bestn)
