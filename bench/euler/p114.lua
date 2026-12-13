-- Project Euler 114: ways to fill a row of 50 with red blocks at least 3 long, gaps between
local n = 50
-- f[i]: ways to fill i cells
local f = {[0] = 1}
for i = 1, n do
	-- first cell empty, or a block of len starting here then a gap (or the end)
	local s = f[i - 1]
	for len = 3, i do
		if len == i then s = s + 1 else s = s + f[i - len - 1] end
	end
	f[i] = s
end
print(f[n])
