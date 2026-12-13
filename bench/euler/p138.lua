-- Project Euler 138: sum of L for the twelve smallest isosceles triangles with h = b +- 1
-- L is half of every 6k+3 th Fibonacci number
local fib = {1, 1}
for i = 3, 80 do fib[i] = fib[i - 1] + fib[i - 2] end
local s = 0
for k = 1, 12 do s = s + fib[6 * k + 3] // 2 end
print(s)
