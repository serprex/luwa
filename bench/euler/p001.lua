-- Project Euler 1: sum of multiples of 3 or 5 below 1000
local s = 0
for i = 1, 999 do
	if i % 3 == 0 or i % 5 == 0 then s = s + i end
end
print(s)
