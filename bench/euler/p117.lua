-- Project Euler 117: ways to tile a row of 50 with tiles of length 1 to 4
local f = {[0] = 1}
for i = 1, 50 do
	local s = 0
	for len = 1, 4 do if i >= len then s = s + f[i - len] end end
	f[i] = s
end
print(f[50])
