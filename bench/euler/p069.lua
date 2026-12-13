-- Project Euler 69: n up to a million with the largest n / phi(n)
-- the answer is the largest product of the first primes
local n, p = 1, 2
local function isprime(x)
	for d = 2, x - 1 do if x % d == 0 then return false end end
	return true
end
while true do
	if isprime(p) then
		if n * p > 1000000 then break end
		n = n * p
	end
	p = p + 1
end
print(n)
