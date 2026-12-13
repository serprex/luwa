-- Project Euler 2: sum of even Fibonacci numbers up to 4 million
local a, b, s = 1, 2, 0
while a <= 4000000 do
	if a % 2 == 0 then s = s + a end
	a, b = b, a + b
end
print(s)
