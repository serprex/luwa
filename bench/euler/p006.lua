-- Project Euler 6: square of sum minus sum of squares for 1 to 100
local s, q = 0, 0
for i = 1, 100 do s = s + i q = q + i * i end
print(s * s - q)
