-- Project Euler 28: sum of diagonals in a 1001x1001 number spiral
local s, v = 1, 1
for side = 2, 1000, 2 do
	for _ = 1, 4 do v = v + side s = s + v end
end
print(s)
