-- Project Euler 116: ways to replace grey tiles in a row of 50 with tiles of one colour
local n, total = 50, 0
for len = 2, 4 do
	local f = {[0] = 1}
	for i = 1, n do f[i] = f[i - 1] + (i >= len and f[i - len] or 0) end
	-- less the row with no coloured tiles
	total = total + f[n] - 1
end
print(total)
