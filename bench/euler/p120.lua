-- Project Euler 120: sum of the largest remainders of (a-1)^n + (a+1)^n mod a^2
-- the largest is 2a * floor((a - 1) / 2)
local s = 0
for a = 3, 1000 do s = s + 2 * a * ((a - 1) // 2) end
print(s)
