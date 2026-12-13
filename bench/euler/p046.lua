-- Project Euler 46: smallest odd composite that is not a prime plus twice a square
local lim = 10000
local comp = {}
for i = 2, lim do
	if not comp[i] then for j = i * i, lim, i do comp[j] = true end end
end
for n = 9, lim, 2 do
	if comp[n] then
		local ok, k = false, 1
		while 2 * k * k < n do
			if not comp[n - 2 * k * k] then ok = true break end
			k = k + 1
		end
		if not ok then print(n) break end
	end
end
