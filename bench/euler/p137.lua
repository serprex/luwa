-- Project Euler 137: 15th golden nugget of the Fibonacci series
-- A(x) = x / (1 - x - x^2) is a whole number n when 5n^2 + 2n + 1 is a square,
-- and those n are F(2k) F(2k + 1)
local f = {1, 1}
for i = 3, 31 do f[i] = f[i - 1] + f[i - 2] end
print(f[30] * f[31])
