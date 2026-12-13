-- Project Euler 100: blue discs in the first arrangement over 10^12 discs with a 1/2 chance of two blue
-- solutions follow b' = 3b + 2n - 2, n' = 4b + 3n - 3, from b = 15, n = 21
local b, n = 15, 21
while n <= 1000000000000 do
	b, n = 3 * b + 2 * n - 2, 4 * b + 3 * n - 3
end
print(b)
