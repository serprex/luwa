-- Project Euler 126: least n with exactly 1000 cuboid layers of n cubes
-- layer k around an a x b x c cuboid has
-- 2(ab + bc + ca) + 4(a + b + c)(k - 1) + 4(k - 1)(k - 2) cubes
local lim = 20000
local count = {}
for i = 1, lim do count[i] = 0 end
local a = 1
while 6 * a * a <= lim do
	local b = a
	while 2 * (a * b + b * b + b * a) <= lim do
		local c = b
		while 2 * (a * b + b * c + c * a) <= lim do
			local k = 1
			while true do
				local n = 2 * (a * b + b * c + c * a) + 4 * (a + b + c) * (k - 1) + 4 * (k - 1) * (k - 2)
				if n > lim then break end
				count[n] = count[n] + 1
				k = k + 1
			end
			c = c + 1
		end
		b = b + 1
	end
	a = a + 1
end
for n = 1, lim do
	if count[n] == 1000 then print(n) break end
end
