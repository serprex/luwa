-- Project Euler 7: 10001st prime
local primes, n = {2}, 3
while #primes < 10001 do
	local isp = true
	for i = 1, #primes do
		local p = primes[i]
		if p * p > n then break end
		if n % p == 0 then isp = false break end
	end
	if isp then primes[#primes + 1] = n end
	n = n + 2
end
print(primes[10001])
