-- Project Euler 3: largest prime factor of 600851475143
local n, f, last = 600851475143, 2, 1
while f * f <= n do
	while n % f == 0 do n = n // f last = f end
	f = f + 1
end
if n > 1 then last = n end
print(last)
