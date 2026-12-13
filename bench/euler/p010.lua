-- Project Euler 10: sum of primes below 2 million
local n = 2000000
local comp = {}
local s = 0
for i = 2, n - 1 do
	if not comp[i] then
		s = s + i
		for j = i * i, n - 1, i do comp[j] = true end
	end
end
print(s)
