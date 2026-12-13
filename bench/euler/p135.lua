-- Project Euler 135: n below a million with exactly ten solutions to x^2 - y^2 - z^2 = n
-- with x = y + d, z = y - d this is n = u v where u = y and v = 4d - y
local lim = 1000000
local count = {}
for i = 1, lim - 1 do count[i] = 0 end
for u = 1, lim - 1 do
	for v = 1, (lim - 1) // u do
		-- need u + v divisible by 4 and v < 3u
		if (u + v) % 4 == 0 and v < 3 * u then
			local n = u * v
			count[n] = count[n] + 1
		end
	end
end
local c = 0
for i = 1, lim - 1 do if count[i] == 10 then c = c + 1 end end
print(c)
